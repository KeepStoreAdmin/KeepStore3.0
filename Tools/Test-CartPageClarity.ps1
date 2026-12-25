[CmdletBinding()]
param([switch]$Mutants, [switch]$SourceOnly, [string]$MutantFilter = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CART-PAGE-CLARITY-1A. Pagina carrello chiara sul telefono: niente testi tecnici, riga dell'offerta per il cliente, X che non
# copre il titolo, barra fissa con totale e "Continua" sotto 1200 px (solo nel passo carrello, mai col pannello di accesso,
# un solo invio), messaggio di accesso in vista e col fuoco dopo "Continua" da anonimo, contatti e "torna su" sopra la barra.
# Prova sul sito LAB (https, 127.0.0.1, porta 18843) da anonimo: mette 2 articoli nel carrello di una sessione nuova, nessun
# ordine. Mutazioni (-Mutants) sulla copia LAB, file rimessi alla fine. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$css = 'Public\assets\keepstore\css\cart-ui.css'
$js = 'Public\assets\keepstore\js\ks-cart-bar.js'
$helper = 'App_Code\ProductPromotionDisplayHelper.vb'
$files = @('carrello.aspx', 'carrello.aspx.vb', $helper, $css, $js)
$fail = 0; $checks = 0
function Check([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p) }

# ---------------- sorgente ----------------
$aspx = Read-Repo 'carrello.aspx'; $vb = Read-Repo 'carrello.aspx.vb'; $help = Read-Repo $helper; $jsText = Read-Repo $js
Check 'S01' ($aspx -notmatch 'regole esistenti' -and $vb -notmatch 'catalogo KeepStore' -and $aspx -notmatch "e' stato") 'nessun testo tecnico nel carrello'
Check 'S02' ($help -match 'Public Function BuildCartOfferText' -and $vb -match 'BuildCartOfferText\(' -and $help -match 'Public Function BuildLegacyOfferText') 'testo dell offerta del carrello separato da quello della scheda'
Check 'S03' ($aspx -match '<div id="ksCartLoginRequired"[^>]*tabindex="-1"' -and $vb -match "getElementById\('ksCartLoginRequired'\).{0,90}behavior:'instant'" -and $aspx -match 'js/ks-cart-bar\.js') 'ancora del pannello di accesso e script della barra'
Check 'S04' ($jsText -match 'btCompleta' -and $jsText -match 'pageshow') 'la barra usa il pulsante vero e si sblocca al ritorno'
if ($SourceOnly) { Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail); if ($fail) { Write-Host 'CART_PAGE_CLARITY_FAIL'; exit 1 }; Write-Host 'CART_PAGE_CLARITY_PASS'; exit 0 }

# ---------------- sito LAB ----------------
function Read-Bytes([string]$p) { if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllBytes($p) }; return $null }
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = Read-Bytes (Join-Path $root $f) }
$siteBytes = @{}; foreach ($f in $files) { $siteBytes[$f] = Read-Bytes (Join-Path $SitePath $f) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$base = 'https://www.taikun.it:18843'
function Write-Site([string]$rel, $bytes) {
    $p = Join-Path $SitePath $rel
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }; return }
    $now = Read-Bytes $p
    if ($null -eq $now -or [Convert]::ToBase64String($now) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }

$helpers = @'
(function(){
function vis(e){return !!e&&!e.hidden&&e.getClientRects().length>0&&getComputedStyle(e).visibility!=='hidden';}
function hit(a,b){return a.left<b.right-1&&a.right>b.left+1&&a.top<b.bottom-1&&a.bottom>b.top+1;}
document.documentElement.style.scrollBehavior='auto';
window.__ksC={
 bar:function(){return document.getElementById('ksCartBar');},
 barOn:function(){return vis(this.bar());},
 barTotal:function(){var b=this.bar();var t=b?b.querySelector('.ks-cart-bar__total'):null;return t?t.textContent.trim():'';},
 subtotal:function(){var s=document.querySelector('.ks-cart-subtotal-value');return s?s.textContent.trim():'';},
 rows:function(){return document.querySelectorAll('.ks-cart-page tr.tf-cart-item').length;},
 xbad:function(){var bad=[];document.querySelectorAll('.ks-cart-page tr.tf-cart-item').forEach(function(r,i){var x=r.querySelector('.ks-cart-remove-button'),t=r.querySelector('.cart-title');if(!vis(x)||!t)return;var a=x.getBoundingClientRect();
   Array.prototype.forEach.call(t.getClientRects(),function(c){if(hit(a,c))bad.push(i+':overlap');});
   r.scrollIntoView({block:'center',behavior:'instant'});a=x.getBoundingClientRect();var e=document.elementFromPoint(a.left+a.width/2,a.top+a.height/2);if(!e||!e.closest('.ks-cart-remove-button'))bad.push(i+':hit='+(e?e.tagName+'.'+e.className:'none'));});return bad.join(',');},
 floats:function(){var t=Array.prototype.slice.call(document.querySelectorAll('.ks-cart-page .btn-increase,.ks-cart-page .btn-decrease,.ks-cart-page input.quantity-product,.ks-cart-page .ks-cart-remove-button,#MainContent_btCompleta,#ksCartBar'));var bad=[];['.ks-wa-contact','#goTop'].forEach(function(s){var e=document.querySelector(s);if(!vis(e))return;var a=e.getBoundingClientRect();t.forEach(function(x){if(vis(x)&&hit(a,x.getBoundingClientRect()))bad.push(s+'>'+(x.id||x.className.split(' ')[0]));});});return bad.join(',');},
 overflow:function(){return document.documentElement.scrollWidth-window.innerWidth;},
 offers:function(){return Array.prototype.map.call(document.querySelectorAll('.ks-cart-page .ks-cart-item-promo'),function(p){return p.innerText.trim().replace(/\s+/g,' ');}).filter(function(t){return t;}).join(' | ');},
 boxes:function(){return Array.prototype.filter.call(document.querySelectorAll('.ks-cart-page .ks-promo-badge'),function(e){return vis(e)&&!e.textContent.trim();}).length;},
 login:function(){var p=document.getElementById('pnlLoginRequired');if(!p)return 'none';var r=p.getBoundingClientRect(),a=document.activeElement;return JSON.stringify({top:Math.round(r.top),bottom:Math.round(r.bottom),vh:window.innerHeight,focus:!!a&&p.contains(a),id:a?a.id||a.tagName:''});}
};
return 1;})()
'@
function Wait-Js($b, [string]$expr, [int]$sec = 40) { for ($i = 0; $i -lt ($sec * 5); $i++) { try { if ([string](Invoke-KsJs $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 200 }; return $false }
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
# scheda in primo piano: da nascosta non arrivano scroll, resize e ResizeObserver
function Open-Page($b, [string]$path) { Open-KsUrl $b ($base + $path) 240 | Out-Null; $null = Invoke-KsCdp $b 'Page.bringToFront' @{}; $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }; $null = Wait-Js $b "document.readyState==='complete'" 90; Start-Sleep -Milliseconds 700; $null = Invoke-KsJs $b $helpers }
function Fill-Cart($b) {
    Open-Page $b '/articoli.aspx?q=mouse'
    for ($k = 0; $k -lt 2; $k++) { $null = Invoke-KsJs $b ("(function(){var seen=[],list=[];document.querySelectorAll('button.js-ks-cart-link').forEach(function(x){var c=x.closest('.card-product')||x.parentElement;if(seen.indexOf(c)<0&&x.offsetParent!==null){seen.push(c);list.push(x);}});var b=list[" + $k + "];if(b){b.click();return 1}return 0})()"); Start-Sleep -Seconds 3 }
    for ($t = 0; $t -lt 5; $t++) { Open-Page $b '/carrello.aspx'; if ((Js $b 'window.__ksC.rows()') -ge '2') { return $true }; Start-Sleep -Seconds 2 }
    return $false
}

# CART-LOGIN-FOCUS-1A. Il riquadro di accesso (o un suo elemento) ha il fuoco ed e tutto in vista sotto l'intestazione, letto due volte.
function Read-Login($b) {
    $bad = ''
    foreach ($ms in 900, 600) {
        Start-Sleep -Milliseconds $ms; $null = Invoke-KsJs $b $helpers; $lg = Js $b 'window.__ksC.login()'
        if ($lg -eq 'none') { return 'pannello assente' }
        $o = $lg | ConvertFrom-Json
        if (-not ($o.focus -and $o.top -ge 90 -and $o.bottom -le $o.vh)) { $bad = $lg }
    }
    return $bad
}
function Test-Login($b, [int]$w) {
    Open-Page $b '/carrello.aspx'
    $null = Invoke-KsJs $b "document.getElementById('MainContent_btCompleta').click();1"
    $null = Wait-Js $b "location.search.indexOf('loginrequired=1')>=0&&document.readyState==='complete'" 40
    $bad = @(); $r = Read-Login $b; if ($r) { $bad += ('clic: ' + $r) }
    if ($w -eq 390) { Check 'T5' ((Js $b 'window.__ksC.barOn()') -eq 'false') 'nessuna barra col pannello di accesso' }
    # Il difetto dipende da chi arriva ultimo fra script e segnalibro: si ripete con lo stile gia in cache.
    for ($n = 1; $n -le $script:loginReps; $n++) {
        Open-KsUrl $b 'about:blank' | Out-Null; Open-KsUrl $b ($base + '/carrello.aspx?loginrequired=1#ksCartLoginRequired') 240 | Out-Null
        $r = Read-Login $b; if ($r) { $bad += ($n.ToString() + ': ' + $r) }
    }
    Check ('T3-' + $w) ($bad.Count -eq 0) ('messaggio di accesso in vista e col fuoco, aperture ' + (1 + $script:loginReps) + ', mancate ' + $bad.Count + ' ' + ($bad -join ' ; '))
    $bad = @()
    for ($n = 1; $n -le 2; $n++) {
        Open-KsUrl $b 'about:blank' | Out-Null; Open-KsUrl $b ($base + '/carrello.aspx?loginrequired=1') 240 | Out-Null
        $r = Read-Login $b; if ($r) { $bad += ($n.ToString() + ': ' + $r) }
    }
    Check ('T3b-' + $w) ($bad.Count -eq 0) ('anche senza segnalibro nell indirizzo, mancate ' + $bad.Count + ' ' + ($bad -join ' ; '))
}
$script:loginReps = 5; $script:onlyLogin = $false

function Invoke-Scenario {
    foreach ($w in $(if ($script:onlyLogin) { @(390) } else { @(390, 320, 430, 1280) })) {
        $mobile = ($w -lt 1200)
        $b = if ($mobile) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 844 -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 }
        try {
            if (-not (Fill-Cart $b)) { Check ('C' + $w) $false ('carrello con 2 articoli a ' + $w + ' px'); continue }
            if ($script:onlyLogin) { Test-Login $b $w; continue }
            $null = Invoke-KsJs $b 'window.scrollTo(0,0);1'; Start-Sleep -Milliseconds 600
            $x = Js $b 'window.__ksC.xbad()'
            Check ('T2-' + $w) ($x -eq '') ('X separata dal titolo e toccabile a ' + $w + ' px ' + $x)
            Check ('T8-' + $w) ([int](Js $b 'window.__ksC.overflow()') -le 1) ('nessuno scorrimento orizzontale a ' + $w + ' px')
            $null = Invoke-KsJs $b 'window.scrollTo(0,0);1'; Start-Sleep -Milliseconds 600
            if (-not $mobile) {
                Check 'T4-1280' ((Js $b 'window.__ksC.barOn()') -eq 'false') 'nessuna barra fissa su desktop'
                Test-Login $b $w
                continue
            }
            $on = (Js $b 'window.__ksC.barOn()') -eq 'true'
            Check ('T4-' + $w) ($on -and (Js $b 'window.__ksC.barTotal()') -ne '' -and (Js $b 'window.__ksC.barTotal()') -eq (Js $b 'window.__ksC.subtotal()')) ('barra in cima con il totale del riepilogo a ' + $w + ' px: ' + (Js $b 'window.__ksC.barTotal()'))
            $fl = ''
            $hgt = [int](Js $b 'document.documentElement.scrollHeight'); $step = [int](Js $b 'Math.round(window.innerHeight/3)')
            for ($y = 0; $y -lt $hgt -and $fl.Length -lt 200; $y += $step) {
                $null = Invoke-KsJs $b ('window.scrollTo(0,' + $y + ');1'); Start-Sleep -Milliseconds 250
                $f = Js $b 'window.__ksC.floats()'; if ($f) { $fl += ($y.ToString() + ':' + $f + ' ') }
            }
            Check ('T7-' + $w) ($fl -eq '') ('contatti e torna su non coprono barra, quantita, X e Continua scorrendo la pagina a ' + $w + ' px ' + $fl)
            $null = Invoke-KsJs $b 'window.scrollTo(0,0);1'; Start-Sleep -Milliseconds 400
            $null = Invoke-KsJs $b "document.getElementById('MainContent_btCompleta').scrollIntoView({block:'center',behavior:'instant'});1"
            Check ('T4v-' + $w) (Wait-Js $b '!window.__ksC.barOn()' 4) ('barra nascosta col pulsante vero in vista a ' + $w + ' px')
            if ($w -ne 390) { continue }
            # T1 testi
            $t = Js $b 'document.body.innerText'
            Check 'T1' ($t -notmatch 'regole esistenti' -and $t -notmatch 'catalogo KeepStore' -and $t -notmatch "e' stato" -and $t -notmatch 'QUANTITA \d' -and $t -notmatch 'SCONTO -') 'nessun testo tecnico ne riga promo del gestionale'
            $of = Js $b 'window.__ksC.offers()'
            Check 'T1o' ($of -match '^Offerta -\d+%' -and (Js $b 'window.__ksC.boxes()') -eq '0') ('riga dell offerta per il cliente, nessun riquadro vuoto: ' + $of)
            # T4b totale aggiornato dopo +
            $null = Invoke-KsJs $b 'window.scrollTo(0,0);1'; Start-Sleep -Milliseconds 500
            $old = Js $b 'window.__ksC.subtotal()'
            $null = Invoke-KsJs $b "document.querySelector('.ks-cart-page tr.tf-cart-item .btn-increase').click();1"
            $changed = Wait-Js $b ("window.__ksC.subtotal()!=='" + $old + "'") 20
            Start-Sleep -Milliseconds 800
            Check 'T4b' ($changed -and (Js $b 'window.__ksC.barTotal()') -eq (Js $b 'window.__ksC.subtotal()')) ('totale della barra aggiornato dopo + : ' + $old + ' -> ' + (Js $b 'window.__ksC.barTotal()'))
            # T6 due tocchi rapidi = un solo invio
            $null = Invoke-KsJs $b "window.__ksSubmits=0;document.getElementById('form1').addEventListener('submit',function(e){window.__ksSubmits++;e.preventDefault();},true);window.scrollTo(0,0);1"
            $null = Wait-Js $b "window.__ksC.barOn()&&!document.getElementById('MainContent_btCompleta').disabled" 20
            $null = Invoke-KsJs $b "var c=document.querySelector('#ksCartBar .ks-cart-bar__cta');c.click();c.click();1"
            Start-Sleep -Milliseconds 1200
            Check 'T6' ((Js $b 'window.__ksSubmits') -eq '1') ('due tocchi sulla barra, invii del form: ' + (Js $b 'window.__ksSubmits'))
            # T3/T5 anonimo: Continua porta al pannello di accesso in vista e col fuoco, senza barra
            Test-Login $b $w
        } catch { Check ('X' + $w) $false ('errore dello scenario a ' + $w + ' px: ' + $_.Exception.Message) } finally { Stop-KsBrowser $b }
    }
}

$mutantTable = [ordered]@{
    'MU1' = @{ File = $css; Old = 'padding-right: 56px; /* CART-PAGE-CLARITY-1A X */'; New = 'padding-right: 0; /* CART-PAGE-CLARITY-1A X */'; Expect = 'T2-390' }
    'MU2' = @{ File = $js; Old = "if (document.getElementById('pnlLoginRequired')) { return; }"; New = 'if (false) { return; }'; Expect = 'T5' }
    'MU3' = @{ File = $js; Old = 'if (locked) { return; }'; New = 'if (false) { return; }'; Expect = 'T6' }
    'MU4' = @{ File = $js; Old = 'if (totalEl.textContent !== text) { totalEl.textContent = text; }'; New = 'if (!totalEl.textContent) { totalEl.textContent = text; }'; Expect = 'T4b' }
    'MU7' = @{ File = $js; Old = 'return r.bottom > 0 && r.bottom <= vh - FLOAT_ZONE;'; New = 'return r.bottom > 0 && r.top < vh;'; Expect = 'T7-390' }
    'MU6' = @{ File = $css; Old = '#goTop { display: none; } /* CART-PAGE-CLARITY-1A floats */'; New = '#goTop { bottom: calc(var(--ks-cart-bar-h, 72px) + 12px); }'; Expect = 'T7-390' }
    'MU5' = @{ File = 'carrello.aspx.vb'; Old = 'If pnlLoginRequired.Visible Then ScriptManager.RegisterStartupScript(Me, Me.GetType(), "focusCartLoginRequired"'; New = 'If False Then ScriptManager.RegisterStartupScript(Me, Me.GetType(), "focusCartLoginRequired"'; Expect = 'T3b-390'; Login = $true }
    'MU8' = @{ File = 'carrello.aspx'; Old = 'class="ks-cart-message ks-cart-message-login" tabindex="-1"'; New = 'class="ks-cart-message ks-cart-message-login"'; Expect = 'T3-390'; Login = $true }
}

try {
    Sync-Site
    Write-Host 'NOTE prima richiesta al LAB (compilazione)'
    try { Invoke-Scenario } catch { Check 'X00' $false ('errore dello scenario: ' + $_.Exception.Message) }
    if ($Mutants) {
        foreach ($k in $mutantTable.Keys) {
            if ($MutantFilter -and $k -notlike $MutantFilter) { continue }
            $mu = $mutantTable[$k]
            if ($null -eq $repoBytes[$mu.File]) { Check $k $false 'mutazione non applicabile (file assente)'; continue }
            $text = $utf8.GetString($repoBytes[$mu.File])
            $count = ([regex]::Matches($text, [regex]::Escape($mu.Old))).Count
            if ($count -ne 1) { Check $k $false ('mutazione non applicabile (' + $count + ')'); continue }
            Sync-Site
            Write-Site $mu.File ($utf8.GetBytes($text.Replace($mu.Old, $mu.New)))
            $saveFail = $script:fail; $saveChecks = $script:checks
            $script:onlyLogin = [bool]$mu['Login']; $script:loginReps = 1
            $out = & { Invoke-Scenario } 6>&1 | Out-String
            $script:onlyLogin = $false; $script:loginReps = 5
            $killed = $out -match ('FAIL ' + [regex]::Escape($mu.Expect) + ' ')
            $script:fail = $saveFail; $script:checks = $saveChecks
            Check $k $killed ('mutazione presa da ' + $mu.Expect)
        }
    }
} finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    if (Get-Command Exit-LabSiteTest -ErrorAction SilentlyContinue) { Exit-LabSiteTest }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CART_PAGE_CLARITY_FAIL'; exit 1 }
Write-Host 'CART_PAGE_CLARITY_PASS'
