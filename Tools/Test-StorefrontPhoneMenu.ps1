[CmdletBinding()]
param([switch]$Mutants, [string]$ShotDir = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# STOREFRONT-PHONE-MENU-1A. Menu del telefono: l'albero del catalogo si scarica in quiete ma entra nella pagina solo quando il
# menu si apre; nei livelli interni niente Home, Contatti, valuta e lingua. Sito LAB (https, 127.0.0.1, porta 18843), solo letture.
# Il ritardo e l'errore dell'albero si simulano nel browser (window.fetch). Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$base = 'https://www.taikun.it:18843'
$css = 'Public\assets\keepstore\css\mobile-menu.css'
$js = 'Public\assets\keepstore\js\ks-page-flags.js'
$files = @('Page.master', $css, $js)
$fail = 0; $checks = 0; $until = ''   # nelle mutazioni lo scenario si ferma al controllo che la deve prendere
$repoBytes = @{}; $siteBytes = @{}
foreach ($f in $files) { $repoBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
# Lo stato da rimettere si legge solo col lucchetto preso.
foreach ($f in $files) { $siteBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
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
# Prima di ogni script della pagina: window.__ksDelay ritarda l'albero, window.__ksBreak lo fa fallire o lo rende non valido.
$hook = @'
(function(){var real=window.fetch;window.__ksTree={asked:0,done:0};
window.fetch=function(u,o){if(!/catalog-menu\.ashx\?m=1/.test(String(u)))return real.apply(this,arguments);
 window.__ksTree.asked++;var mode=sessionStorage.getItem('ksMode')||'';
 if(mode==='error')return Promise.reject(new Error('prova'));
 var p=real.apply(this,arguments).then(function(r){return r.text()});
 if(mode==='hold')p=p.then(function(t){return new Promise(function(ok){window.__ksRelease=function(){ok(t)}})});
 if(mode==='bad')p=Promise.resolve('<p>altro</p>');
 return p.then(function(t){window.__ksTree.done++;return new Response(t,{status:200})});};})();
'@
$state = @'
(function(){var m=document.getElementById('mobileMenu'),r=document.getElementById('ks-mobile-catalog-root');
function vis(e){return !!e&&e.getClientRects().length>0&&getComputedStyle(e).visibility!=='hidden'}
var nav=[].slice.call(m.querySelectorAll('.ks-mobile-primary-nav > li')).filter(function(l){return !l.classList.contains('ks-mobile-catalog-root')});
var rows=[].filter.call(m.querySelectorAll('.ks-mobile-catalog-root .sub-nav-link'),vis);
var a=document.activeElement;
return JSON.stringify({visible:document.visibilityState,total:document.querySelectorAll('*').length,menu:m.querySelectorAll('*').length,loaded:r.getAttribute('data-ks-menu-loaded')||'',bound:String(m.__ksPanelsBound),
 asked:window.__ksTree.asked,done:window.__ksTree.done,open:m.classList.contains('show'),title:m.querySelector('.ks-mobile-catalog-title').textContent.trim(),
 rows:rows.length,links:rows.filter(function(e){return e.tagName==='A'}).length,first:rows.length?rows[0].textContent.trim():'',fixed:nav.filter(vis).map(function(l){return l.textContent.trim()}).join(','),money:vis(m.querySelector('.bar-lang')),
 marks:[].map.call(m.querySelectorAll('[aria-current=location]'),function(e){return e.getAttribute('href')}).join(' '),anc:m.querySelectorAll('[data-ks-current-path=ancestor]').length,
 focusIn:m.contains(a),focusHidden:!!(a&&m.contains(a)&&a!==m&&!vis(a)),focus:a?(a.className||a.tagName):'',scroll:Math.round(m.querySelector('.mb-body').scrollTop)});})()
'@
function State($b) { $s = ConvertFrom-Json ([string](Invoke-KsJs $b $state)); if ($s.visible -ne 'visible') { throw 'PAGINA_NON_VALIDA: scheda nascosta' }; return $s }
function Wait-Js($b, [string]$expr, [int]$sec = 15) { for ($i = 0; $i -lt ($sec * 10); $i++) { try { if ([string](Invoke-KsJs $b $expr) -eq 'true') { return $true } } catch { }; Start-Sleep -Milliseconds 100 }; return $false }
function Open-Page($b, [string]$path, [string]$mode = '') {
    if ($script:started) { $null = Invoke-KsJs $b ("sessionStorage.setItem('ksMode','" + $mode + "');1") }
    Open-KsUrl $b ($base + $path) 300 | Out-Null
    $script:started = $true
    $null = Invoke-KsCdp $b 'Page.bringToFront' @{}
    $null = Wait-Js $b "document.readyState==='complete'" 60
    $null = Wait-Js $b 'window.__ksTree.asked>0' 10
    if ($mode -eq '') { $null = Wait-Js $b 'window.__ksTree.done>0' 15 }
    Start-Sleep -Milliseconds 900
}
function Open-Menu($b) { Invoke-KsClick $b 'button.mobile-button' -NoWait; $null = Wait-Js $b "(function(){var c=document.getElementById('mobileMenu').classList;return c.contains('show')&&!c.contains('showing')})()"; Start-Sleep -Milliseconds 300 }
function Close-Menu($b) { $null = Invoke-KsJs $b "document.querySelector('#mobileMenu .btn-close-mb').click();1"; $null = Wait-Js $b "(function(){var c=document.getElementById('mobileMenu').classList;return !c.contains('show')&&!c.contains('hiding')})()"; Start-Sleep -Milliseconds 300 }
function Enter-Level($b, [int]$index) {
    $t = [string](Invoke-KsJs $b "document.querySelector('#mobileMenu .ks-mobile-catalog-title').textContent")
    $null = Invoke-KsJs $b ("(function(){var x=[].filter.call(document.querySelectorAll('#mobileMenu .ks-mobile-catalog-root button.sub-nav-link'),function(e){return e.getClientRects().length})[" + $index + "];x.focus();x.click();return 1})()")
    $null = Wait-Js $b ("document.querySelector('#mobileMenu .ks-mobile-catalog-title').textContent!==" + (ConvertTo-Json $t -Compress)); $null = Wait-Js $b "document.activeElement===document.querySelector('#mobileMenu .ks-mobile-catalog-back')" 3; Start-Sleep -Milliseconds 200
}
function Go-Back($b) { $null = Invoke-KsJs $b "document.querySelector('#mobileMenu .ks-mobile-catalog-back').click();1"; Start-Sleep -Milliseconds 600 }
function Save-Shot($b, [string]$name) { if ($ShotDir) { Save-KsScreenshot $b (Join-Path $ShotDir ($name + '.png')) } }

function Invoke-Scenario {
    $script:started = $false
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        $null = Invoke-KsCdp $b 'Page.enable' @{}
        $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = $hook }
        $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
        Open-Page $b '/Contattaci.aspx'; $s = State $b
        $closedTotal = [int]$s.total
        Check 'P1' ([int]$s.done -eq 1 -and $s.loaded -eq '' -and [int]$s.menu -lt 200) ('menu chiuso: albero scaricato (' + $s.done + ') e fuori dalla pagina, menu ' + $s.menu + ' elementi, pagina ' + $s.total)
        Open-Menu $b; $s = State $b
        Check 'P2' ($s.open -and $s.loaded -eq '1' -and $s.bound -eq 'true' -and $s.title -eq 'Catalogo' -and [int]$s.rows -gt 5 -and [int]$s.menu -gt 1000 -and [int]$s.asked -eq 1) ('menu aperto: livelli pronti, ' + $s.rows + ' settori, pagina ' + $s.total + ' elementi, richieste ' + $s.asked)
        Check 'P3' ($s.focusIn -and -not $s.focusHidden) ('fuoco nel menu: ' + $s.focus)
        Check 'P4' ($s.fixed -eq 'Home,Contatti' -and $s.money) ('primo livello: voci fisse "' + $s.fixed + '", valuta e lingua ' + $s.money)
        Save-Shot $b 'livello-1'
        Enter-Level $b 0; $s = State $b; $sector = $s.title
        Check 'P5' ($s.title -ne 'Catalogo' -and $s.first -eq ('Tutto in ' + $s.title) -and $s.fixed -eq '' -and -not $s.money) ('secondo livello "' + $s.title + '": voci fisse "' + $s.fixed + '", valuta ' + $s.money)
        $lines = [string](Invoke-KsJs $b "(function(){var l=[].filter.call(document.querySelectorAll('#mobileMenu .ks-mobile-catalog-root .sub-nav-menu > li'),function(e){return e.getClientRects().length});return [l[0],l[1]].map(function(e){var c=getComputedStyle(e);return c.borderBottomWidth+' '+c.borderBottomStyle+' '+c.borderBottomColor}).join('|')})()")
        Check 'P6' ($lines.Split('|')[0] -eq $lines.Split('|')[1] -and $lines -notmatch '^0px') ('linea sotto "Tutto in" come le altre: ' + $lines)
        Save-Shot $b 'livello-2'
        Enter-Level $b 0; $s = State $b
        Check 'P7' ($s.title.StartsWith($sector + ' / ') -and $s.fixed -eq '' -and -not $s.money -and $s.focusIn -and -not $s.focusHidden) ('terzo livello "' + $s.title + '": voci fisse "' + $s.fixed + '", valuta ' + $s.money + ', fuoco ' + $s.focus + ' dentro ' + $s.focusIn + ' nascosto ' + $s.focusHidden)
        Close-Menu $b; Open-Menu $b; $s = State $b
        Check 'P8' ($s.title.StartsWith($sector + ' / ') -and $s.fixed -eq '' -and [int]$s.asked -eq 1) 'chiuso e riaperto: stesso livello, nessuna nuova richiesta'
        Go-Back $b; Go-Back $b; $s = State $b
        Check 'P9' ($s.title -eq 'Catalogo' -and $s.fixed -eq 'Home,Contatti' -and $s.money -and $s.focus -match 'sub-nav-link') 'ritorno al primo livello: voci fisse di nuovo presenti, fuoco sul settore'
        # ritorno dal fondo: stessa posizione di prima
        $null = Invoke-KsJs $b "document.querySelector('#mobileMenu .mb-body').scrollTop=99999;1"; Start-Sleep -Milliseconds 200
        $before = [int](State $b).scroll
        $last = [int][string](Invoke-KsJs $b "[].filter.call(document.querySelectorAll('#mobileMenu .ks-mobile-catalog-root button.sub-nav-link'),function(e){return e.getClientRects().length}).length") - 1
        Enter-Level $b $last; $mid = [int](State $b).scroll; Go-Back $b; $after = [int](State $b).scroll
        Check 'P10' ($before -gt 50 -and $mid -eq 0 -and [Math]::Abs($after - $before) -le 2) ('ritorno dal fondo: ' + $before + ' -> ' + $mid + ' -> ' + $after)

        # fuoco su Indietro a ogni ingresso, in momenti diversi del fotogramma; i passaggi senza fotogrammi (scheda ferma) non contano
        $r = ([string](Invoke-KsJs $b "(async function(){var k=document.querySelector('.ks-mobile-catalog-back'),ok=0,lost=0,w=function(m){return new Promise(function(r){setTimeout(r,m)})};for(var i=0;i<24;i++){await w(i%17);var x=[].filter.call(document.querySelectorAll('#mobileMenu .ks-mobile-catalog-root button.sub-nav-link'),function(e){return e.getClientRects().length})[0];x.focus();x.click();var f=0;requestAnimationFrame(function(){requestAnimationFrame(function(){f=1})});for(var n=0;n<30&&!f;n++)await w(20);await w(60);if(f){if(document.activeElement===k)ok++;else lost++}k.click();await w(150)}return ok+'|'+lost})()")).Split('|')
        Check 'P24' ([int]$r[0] -ge 12 -and $r[1] -eq '0') ('entrando in un livello il fuoco va su Indietro: ' + $r[0] + ' volte, perso ' + $r[1])

        # posizione corrente
        $cat = [string](Invoke-KsJs $b "document.querySelector('#mobileMenu [data-ks-path^=\""c:\""][data-ks-path$=\"":all\""]').getAttribute('href')")
        Open-Page $b ('/' + $cat); $s = State $b
        Check 'P11' ($s.loaded -eq '') 'pagina di una categoria: albero ancora fuori'
        Open-Menu $b; $s = State $b
        Check 'P12' ($s.marks -eq $cat -and [int]$s.anc -eq 2) ('posizione segnata all''apertura: ' + $s.marks + ', rami ' + $s.anc)

        # albero in ritardo
        Open-Page $b '/Contattaci.aspx' 'hold'
        Open-Menu $b; $s = State $b
        Check 'P13' ($s.loaded -eq '' -and [int]$s.links -gt 5 -and $s.links -eq $s.rows -and $s.fixed -eq 'Home,Contatti') ('aperto prima dell''arrivo: ' + $s.links + ' settori come collegamenti')
        $null = Invoke-KsJs $b 'window.__ksRelease();1'; Start-Sleep -Milliseconds 700
        Enter-Level $b 0; $s = State $b
        Check 'P14' ($s.loaded -eq '1' -and $s.title -eq $sector -and $s.fixed -eq '') 'arrivato a menu aperto: i livelli funzionano'
        Open-Page $b '/Contattaci.aspx' 'hold'
        Open-Menu $b
        $null = Invoke-KsJs $b "document.querySelector('#mobileMenu .ks-mobile-catalog-root a.sub-nav-link').focus();window.__ksRelease();1"; Start-Sleep -Milliseconds 700; $s = State $b
        Check 'P15' ($s.loaded -eq '' -and $s.focus -match 'sub-nav-link') 'arrivato col fuoco nell''elenco: niente si sposta'
        Close-Menu $b; Open-Menu $b; $s = State $b
        Check 'P16' ($s.loaded -eq '1' -and $s.bound -eq 'true' -and [int]$s.asked -eq 1) 'alla riapertura i livelli ci sono'
        Open-Page $b '/Contattaci.aspx' 'hold'
        Open-Menu $b; Close-Menu $b
        $null = Invoke-KsJs $b 'window.__ksRelease();1'; Start-Sleep -Milliseconds 700; $s = State $b
        Check 'P17' ($s.loaded -eq '') 'arrivato a menu gia richiuso: resta fuori'
        Open-Menu $b; $s = State $b
        Check 'P18' ($s.loaded -eq '1' -and [int]$s.asked -eq 1) 'e si usa alla riapertura senza nuova richiesta'

        # dito appoggiato sull'elenco mentre l'albero arriva (su iOS il fuoco non si sposta)
        Open-Page $b '/Contattaci.aspx' 'hold'
        Open-Menu $b
        $null = Invoke-KsJs $b "(function(){var a=document.querySelector('#mobileMenu .ks-mobile-catalog-root a.sub-nav-link');a.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,pointerType:'touch'}));window.__ksRelease();return 1})()"; Start-Sleep -Milliseconds 700; $s = State $b
        $null = Invoke-KsJs $b "document.dispatchEvent(new PointerEvent('pointerup',{bubbles:true,pointerType:'touch'}));1"; Start-Sleep -Milliseconds 600
        Close-Menu $b; Open-Menu $b; $r = State $b
        Check 'P23' ($s.loaded -eq '' -and $r.loaded -eq '1') 'dito appoggiato: l''elenco non cambia, livelli alla riapertura'

        # errore e contenuto non valido
        Open-Page $b '/Contattaci.aspx' 'error'
        Open-Menu $b; Start-Sleep -Milliseconds 300; $s = State $b
        Check 'P19' ($s.loaded -eq '' -and [int]$s.links -gt 5 -and [int]$s.asked -eq 2) ('rete assente: collegamenti, nuova richiesta all''apertura (' + $s.asked + ')')
        Close-Menu $b; $null = Invoke-KsJs $b "sessionStorage.setItem('ksMode','');1"
        Open-Menu $b; $null = Wait-Js $b "document.getElementById('ks-mobile-catalog-root').getAttribute('data-ks-menu-loaded')==='1'" 8; $s = State $b
        Check 'P20' ($s.loaded -eq '1' -and $s.bound -eq 'true') 'rete tornata: livelli pronti'
        Open-Page $b '/Contattaci.aspx' 'bad'
        Open-Menu $b; Start-Sleep -Milliseconds 300; $s = State $b
        Check 'P21' ($s.loaded -eq '' -and [int]$s.links -gt 5) 'risposta non valida: restano i collegamenti'

        # computer
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 1280; height = 800; deviceScaleFactor = 1; mobile = $false }
        $null = Invoke-KsJs $b "sessionStorage.setItem('ksMode','');1"
        Open-KsUrl $b ($base + '/Contattaci.aspx') 300 | Out-Null; Start-Sleep -Seconds 4; $s = State $b
        Check 'P22' ([int]$s.asked -eq 0 -and $s.loaded -eq '') 'computer: albero del telefono mai chiesto'
    } catch { if ($_.Exception.Message -ne 'FERMATA') { Check 'PX' $false ('errore dello scenario: ' + $_.Exception.Message + ' riga ' + $_.InvocationInfo.ScriptLineNumber) } } finally { Stop-KsBrowser $b }
}

$mutantTable = [ordered]@{
    'MU1' = @{ File = $js; Old = 'if (opened) apply();'; New = 'apply();'; Expect = 'P1' }
    'MU2' = @{ File = $js; Old = "drawer.classList.toggle('ks-mobile-sublevel', !!parent);"; New = ''; Expect = 'P5' }
    'MU3' = @{ File = $js; Old = 'if (state === 2) apply(); else load();'; New = 'load();'; Expect = 'P2' }
    'MU4' = @{ File = $js; Old = "(touching || root.contains(document.activeElement))"; New = 'touching'; Expect = 'P15' }
    'MU5' = @{ File = $css; Old = '.ks-mobile-catalog-stage .sub-nav-menu > li:not(.nav-mb-item):not(:last-child)'; New = '.ks-mobile-off'; Expect = 'P6' }
    'MU6' = @{ File = $js; Old = 'opened = false;'; New = ''; Expect = 'P17' }
    'MU8' = @{ File = $js; Old = "      returning = false;`r`n"; New = "      returning = false; back.disabled = true; window.setTimeout(function () { back.disabled = false; }, 40);`r`n"; Expect = 'P24' }
    'MU7' = @{ File = $js; Old = "(touching || root.contains(document.activeElement))"; New = 'root.contains(document.activeElement)'; Expect = 'P23' }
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
            Check $k ($out -match ('FAIL ' + $mu.Expect + ' ') -and $out -notmatch 'FAIL PX ') ('mutazione presa da ' + $mu.Expect)
        }
    }
} finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    if (Get-Command Exit-LabSiteTest -ErrorAction SilentlyContinue) { Exit-LabSiteTest }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'STOREFRONT_PHONE_MENU_FAIL'; exit 1 }
Write-Host 'STOREFRONT_PHONE_MENU_PASS'
