[CmdletBinding()]
param([switch]$Mutants, [string]$ShotDir = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# STOREFRONT-HEADER-ANON-1A. Intestazione: il visitatore legge "Accedi", il cliente il nome dell'area; nessun cerchio quando un
# contatore e zero; il confronta conserva il numero in ogni pagina. Sito LAB (https, 127.0.0.1, porta 18843): un visitatore nuovo e
# l'utente di prova PROVA (solo accesso). Nessun ordine e nessuna scrittura diretta nel database. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$ascx = 'Public\ui\controls\SiteHeader.ascx'
$vb = 'Public\ui\controls\SiteHeader.ascx.vb'
$css = 'Public\assets\keepstore\css\ks-ui.css'
$js = 'Public\assets\keepstore\js\keepstore-cart-state.js'
$files = @('Page.master', $ascx, $vb, $css, $js)
$fail = 0; $checks = 0; $until = ''   # nelle mutazioni lo scenario si ferma al controllo che la deve prendere
$repoBytes = @{}; $siteBytes = @{}
foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
# Lo stato da rimettere si legge solo col lucchetto preso.
foreach ($f in $files) { $siteBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
function Check([string]$id, [bool]$ok, [string]$text) {
    $script:checks++
    if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) }
    if ($script:until -eq $id) { throw 'FERMATA' }
}
function Write-Site([string]$rel, [byte[]]$bytes) {
    $p = Join-Path $SitePath $rel
    if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($p)) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}

# Nome accessibile dei collegamenti dell'intestazione: aria-label, altrimenti il testo che non e in display:none.
$helpers = @'
(function(){
function vis(e){return !!e&&e.getClientRects().length>0&&getComputedStyle(e).visibility!=='hidden';}
function text(n){if(n.nodeType===3)return n.nodeValue;if(n.nodeType!==1||getComputedStyle(n).display==='none')return '';return [].map.call(n.childNodes,text).join(' ');}
function name(e){return e?(e.getAttribute('aria-label')||text(e)).replace(/\s+/g,' ').trim():'';}
function box(e){return {shown:vis(e),n:e?e.textContent.trim():''};}
function q(s){return document.querySelector(s);}
window.__ksH={
 state:function(){
  var w=q('.tf-header [id$=lblWishlistCount]');
  return JSON.stringify({visible:document.visibilityState,
   account:name(q('[id$=lnkAccount]')),accountShown:vis(q('[id$=lnkAccount]')),phone:name(q('[id$=lnkAccountMobile]')),phoneShown:vis(q('[id$=lnkAccountMobile]')),
   menu:q('[id$=lnkAccountMobileButton]').textContent.trim(),
   wish:box(w?w.parentNode:null),wishName:name(w?w.closest('a'):null),compare:box(q('#ksCompareCount')),compareName:name(q('#ksCompareHeaderLink')),
   cart:box(q('.tf-header .nav-shop-cart [data-ks-cart-count]')),cartPhone:box(q('.tf-header [data-ks-mobile-cart] [data-ks-cart-count]')),
   circles:[].filter.call(document.querySelectorAll('.tf-header .count-box'),vis).length,
   side:(q('.ks-mini-cart-count [data-ks-cart-count]')||{textContent:''}).textContent.trim(),
   sideHidden:!!q('.ks-mini-cart-count [data-ks-cart-count]')&&getComputedStyle(q('.ks-mini-cart-count [data-ks-cart-count]')).display==='none'});
 },
 server:async function(){
  var d=new DOMParser().parseFromString(await (await fetch('/Contattaci.aspx',{cache:'no-store'})).text(),'text/html');
  var all=[].slice.call(d.querySelectorAll('.tf-header .count-box'));
  return JSON.stringify({all:all.length,on:all.filter(function(e){return !e.hasAttribute('data-ks-count-zero')}).map(function(e){return e.textContent.trim()}).join(',')});
 }
};
return 1;})()
'@
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
function Wait-Js($b, [string]$expr, [int]$sec = 20) { for ($i = 0; $i -lt ($sec * 5); $i++) { try { if ((Js $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 200 }; return $false }
# scheda in primo piano: da nascosta non arrivano fotogrammi ed eventi
function Open-Page($b, [string]$path) { Open-KsUrl $b ($base + $path) 300 | Out-Null; $null = Invoke-KsCdp $b 'Page.bringToFront' @{}; $null = Wait-Js $b "document.readyState==='complete'" 60; Start-Sleep -Milliseconds 400; $null = Invoke-KsJs $b $helpers }
function State($b) { $s = ConvertFrom-Json (Js $b 'window.__ksH.state()'); if ($s.visible -ne 'visible') { throw 'PAGINA_NON_VALIDA: scheda nascosta' }; return $s }
function Set-Width($b, [int]$w, [int]$h) { $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = $w; height = $h; deviceScaleFactor = 1; mobile = ($w -lt 768) }; Start-Sleep -Milliseconds 300 }
function Save-Shot($b, [string]$name) { if ($ShotDir) { Save-KsScreenshot $b (Join-Path $ShotDir ($name + '.png')) } }

function Invoke-Scenario {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1440 -Height 900
    try {
        Set-Width $b 1440 900
        Open-Page $b '/Contattaci.aspx'; $s = State $b
        Check 'H1' ($s.accountShown -and $s.account -eq 'Accedi' -and $s.menu -eq 'Accedi') ('visitatore, computer: "' + $s.account + '", menu "' + $s.menu + '"')
        Check 'H2' ($s.circles -eq 0 -and $s.wish.n -eq '0' -and $s.compare.n -eq '0' -and $s.cart.n -eq '0') ('nessun cerchio a zero: ' + $s.circles)
        Check 'H3' ($s.wishName -eq 'Wishlist' -and $s.compareName -eq 'Confronta') ('nomi a zero: "' + $s.wishName + '", "' + $s.compareName + '"')
        Check 'H4' ($s.side -eq '0' -and -not $s.sideHidden) ('il carrello laterale scrive ancora ' + $s.side)
        $r = ConvertFrom-Json (Js $b 'window.__ksH.server()')
        Check 'H5' ($r.all -eq 4 -and $r.on -eq '') ('HTML del server: ' + $r.all + ' contatori, accesi "' + $r.on + '"')
        Save-Shot $b 'visitatore-1440'
        Set-Width $b 390 844; $s = State $b
        Check 'H6' ($s.phoneShown -and $s.phone -eq 'Accedi' -and $s.circles -eq 0) ('visitatore, telefono: "' + $s.phone + '", cerchi ' + $s.circles)
        Save-Shot $b 'visitatore-390'

        # carrello: aggiunta vera senza ricarica
        Set-Width $b 1440 900
        Open-Page $b '/articoli.aspx?q=mouse'
        $null = Invoke-KsJs $b "(function(){window.__ksNoReload=1;var x=[].filter.call(document.querySelectorAll('button.js-ks-cart-link'),function(e){return e.offsetParent!==null})[0];x.click();return 1})()"
        $null = Wait-Js $b "document.querySelector('.tf-header .nav-shop-cart [data-ks-cart-count]').textContent.trim()!=='0'" 30; Start-Sleep -Milliseconds 300; $s = State $b
        Check 'H7' ((Js $b 'window.__ksNoReload===1') -eq 'true' -and $s.cart.shown -and [int]$s.cart.n -gt 0) ('aggiunta senza ricarica: cerchio ' + $s.cart.n)
        $null = Invoke-KsJs $b "[].forEach.call(document.querySelectorAll('[data-ks-cart-count]'),function(e){e.textContent='0'});1"; Start-Sleep -Milliseconds 200; $s = State $b
        Check 'H8' (-not $s.cart.shown -and $s.side -eq '0' -and -not $s.sideHidden) 'numero riportato a zero da uno script: cerchio spento'

        # confronta: aggiunta vera, poi una pagina senza keepstore-product.js, un'altra scheda, lo svuotamento
        $null = Invoke-KsJs $b "document.querySelector('.js-ks-compare').click();1"; Start-Sleep -Milliseconds 500; $s = State $b
        Check 'H9' ($s.compare.shown -and $s.compare.n -eq '1' -and $s.compareName -eq 'Confronta 1') ('confronta: cerchio ' + $s.compare.n)
        Open-Page $b '/Contattaci.aspx'; $s = State $b
        Check 'H10' ((Js $b "!document.querySelector('script[src*=\""keepstore-product.js\""]')") -eq 'true' -and $s.compare.shown -and $s.compare.n -eq '1') ('confronta dopo il cambio di pagina: ' + $s.compare.n)
        Check 'H11' ($s.cart.shown -and [int]$s.cart.n -gt 0) ('carrello dopo il cambio di pagina: ' + $s.cart.n)
        $r = ConvertFrom-Json (Js $b 'window.__ksH.server()')
        Check 'H12' ($r.on -ne '' -and @($r.on.Split(',')).Count -eq 2) ('HTML del server col carrello pieno: accesi ' + $r.on + ' (computer e telefono)')
        Save-Shot $b 'con-articoli-1440'
        Set-Width $b 390 844; $s = State $b
        Check 'H13' ($s.cartPhone.shown -and [int]$s.cartPhone.n -gt 0) ('telefono: cerchio del carrello ' + $s.cartPhone.n)
        Set-Width $b 1440 900
        $null = Invoke-KsJs $b "localStorage.removeItem('ks_compare_products');window.dispatchEvent(new StorageEvent('storage',{key:'ks_compare_products'}));1"; Start-Sleep -Milliseconds 200; $s = State $b
        Check 'H14' (-not $s.compare.shown -and $s.compare.n -eq '0') 'confronta svuotato in un''altra scheda: cerchio spento'
        $null = Invoke-KsJs $b "localStorage.setItem('ks_compare_products','[{},{}]');window.dispatchEvent(new PageTransitionEvent('pageshow',{persisted:false}));1"; Start-Sleep -Milliseconds 200; $s = State $b
        Check 'H19' ($s.compare.shown -and $s.compare.n -eq '2') ('ritorno sulla pagina: confronta riletto, ' + $s.compare.n)
        $null = Invoke-KsJs $b "localStorage.setItem('ks_compare_products','{rotto');window.dispatchEvent(new StorageEvent('storage',{key:'ks_compare_products'}));1"; Start-Sleep -Milliseconds 200; $s = State $b
        $null = Invoke-KsJs $b "localStorage.removeItem('ks_compare_products');1"
        Check 'H15' (-not $s.compare.shown) 'dato del confronta illeggibile: zero, nessun errore'

        # cliente
        Open-Page $b '/login.aspx'
        Set-KsValue $b '#MainContent_tbUsername' $testUser; Set-KsValue $b '#MainContent_tbPassword' (Get-Secret)
        Invoke-KsClick $b '#MainContent_btnLogin'; Start-Sleep -Seconds 2
        Open-Page $b '/Contattaci.aspx'; $s = State $b
        Check 'H16' ($s.account -match '^Ciao ?, .+' -and $s.menu -eq 'Account') ('cliente, computer: saluto col nome, menu "' + $s.menu + '"')
        Set-Width $b 390 844; $s = State $b
        Check 'H17' ($s.phoneShown -and $s.phone -eq 'La tua Dashboard') ('cliente, telefono: "' + $s.phone + '"')
        Check 'H18' (($s.wish.n -eq '0') -or ($s.wishName -eq ('Wishlist ' + $s.wish.n))) ('wishlist del cliente: "' + $s.wishName + '"')
    } catch { if ($_.Exception.Message -ne 'FERMATA') { Check 'HX' $false ('errore dello scenario: ' + $_.Exception.Message + ' riga ' + $_.InvocationInfo.ScriptLineNumber) } } finally { Stop-KsBrowser $b }
}

$mutantTable = [ordered]@{
    'MU1' = @{ File = $css; Old = '[data-ks-count-zero] { display: none !important; }'; New = '[data-ks-count-zero] { display: none; }'; Expect = 'H2' }
    'MU2' = @{ File = $js; Old = "> 0) badge.removeAttribute('data-ks-count-zero');"; New = '> 0) return;'; Expect = 'H7' }
    'MU3' = @{ File = $js; Old = 'new MutationObserver(function () { syncHeaderCount(badge); })'; New = 'new MutationObserver(function () { if (parseFloat(badge.textContent) > 0) syncHeaderCount(badge); })'; Expect = 'H8' }
    'MU4' = @{ File = $js; Old = 'badge.textContent = String(Array.isArray(list) ? list.length : 0);'; New = ''; Expect = 'H10' }
    'MU5' = @{ File = $vb; Old = 'If(isLogged, "La tua Dashboard", "Accedi")'; New = '"La tua Dashboard"'; Expect = 'H6' }
    'MU6' = @{ File = $vb; Old = 'If(quantity > 0, String.Empty, " data-ks-count-zero")'; New = 'String.Empty'; Expect = 'H5' }
    'MU7' = @{ File = $js; Old = "function (event) {`r`n    syncCompareCount();"; New = 'function (event) {'; Expect = 'H19' }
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
            Check $k ($out -match ('FAIL ' + $mu.Expect + ' ') -and $out -notmatch 'FAIL HX ') ('mutazione presa da ' + $mu.Expect)
        }
    }
} finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    Close-LabSite
    if (Get-Command Exit-LabSiteTest -ErrorAction SilentlyContinue) { Exit-LabSiteTest }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'STOREFRONT_HEADER_ANON_FAIL'; exit 1 }
Write-Host 'STOREFRONT_HEADER_ANON_PASS'
