[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 360/390/430, tablet 768, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [int[]]$Widths = @(360, 390, 430, 768, 1280)
)

# MOBILE-NAV-FLOW-1A - navigazione da smartphone (04/12/2026).
# (1) Sotto 992 px l'intestazione torna a ricomparire scorrendo in su (comportamento del tema, bloccato da position:relative
#     iniettato da ks-page-flags.js), senza salto quando si risale verso la cima; z-index 1045 a tutte le larghezze, sotto
#     filtri, modali e pannelli laterali (oggi in cima al catalogo copriva titolo e X dei Filtri).
# (2) Nei risultati del catalogo il campo di ricerca mostra la parola cercata (solo nel GET iniziale, mai nei postback).
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulle pagine vere.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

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
    $b = $text.IndexOf($end, $a + $start.Length); if ($b -lt 0) { return '' }
    return $text.Substring($a, $b - $a)
}

$HeaderRule = "      '.ks-header-ui{position:relative;z-index:1045;}@media (max-width:991.98px){.ks-header-ui{position:sticky;}.ks-header-ui[style*=unset]{top:0!important;}.ks-header-ui:has(.ks-search-host :focus){top:0!important;}}',"
# S01 regola dell'intestazione: relativa sopra 992, sticky sotto, z 1045, niente salto, ferma mentre si scrive; pannello suggerimenti.
function Test-Flags([string]$js) {
    return ($js.Contains("`n" + $HeaderRule + "`n") -and
            -not $js.Contains('.ks-header-ui{position:relative;z-index:1500;}') -and
            $js.Contains("'.ks-suggest{overscroll-behavior:contain;}',"))
}
# S02 campo riempito solo nel GET iniziale del catalogo, stesso testo della ricerca (articoli.aspx.vb QS q 80, senza #up).
function Test-Header([string]$vb) {
    $load = Get-Block $vb 'Protected Sub Page_Load(' 'End Sub'
    $fill = Get-Block $vb 'Private Sub FillSearchBoxesFromQuery()' 'End Sub'
    return ($load -ne '' -and $fill -ne '' -and
            $load.Contains("        If Not IsPostBack Then`n            BindHeaderData()`n            DispatchNativeMobileSearch()`n            FillSearchBoxesFromQuery()`n        End If") -and
            $fill.Contains('If Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) OrElse') -and
            $fill.Contains('Not String.Equals(Request.AppRelativeCurrentExecutionFilePath, "~/articoli.aspx", StringComparison.OrdinalIgnoreCase) Then Return') -and
            $fill.Contains('Dim text As String = If(Request.QueryString("q"), String.Empty).Trim()') -and
            $fill.Contains('If text.Length > 80 Then text = text.Substring(0, 80)') -and
            $fill.Contains('text = text.Replace("%23up", "").Replace("#up", "")') -and
            $fill.Contains('tbCerca.Text = text') -and $fill.Contains('tbCercaMobile.Text = text') -and
            -not $fill.Contains('Encode'))
}
function Test-Master([string]$master) { return $master.Contains('js/ks-page-flags.js") %>?v=20261204-mobile-nav-flow-1a"') }

$flags = Read-Repo 'Public/assets/keepstore/js/ks-page-flags.js'
$header = Read-Repo 'Public/ui/controls/SiteHeader.ascx.vb'
$master = Read-Repo 'Page.master'
Check (Test-Flags $flags) 'S01 intestazione sticky sotto 992, z 1045, senza salto'
Check (Test-Header $header) 'S02 campo di ricerca riempito nel GET iniziale del catalogo'
Check (Test-Master $master) 'S03 versione dello script'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Flags (Mutate $flags '{.ks-header-ui{position:sticky;}' '{.ks-header-ui{position:relative;}' 'M01')) 'M01 position relative di nuovo'
    Detected (Test-Flags (Mutate $flags 'position:relative;z-index:1045;' 'position:relative;z-index:1500;' 'M02')) 'M02 z-index 1500 sopra filtri e modali'
    Detected (Test-Flags (Mutate $flags '.ks-header-ui[style*=unset]{top:0!important;}' '' 'M03')) 'M03 salto a meta risalita'
    Detected (Test-Flags (Mutate $flags '@media (max-width:991.98px){.ks-header-ui{position:sticky;}' '@media all{.ks-header-ui{position:sticky;}' 'M04')) 'M04 sticky anche sul computer'
    Detected (Test-Header (Mutate $header "            FillSearchBoxesFromQuery()`n        End If" "        End If`n        FillSearchBoxesFromQuery()" 'M05')) 'M05 campo riempito anche nei postback'
    Detected (Test-Header (Mutate $header 'tbCerca.Text = text' 'tbCerca.Text = HttpUtility.HtmlEncode(text)' 'M06')) 'M06 doppia codifica'
    Detected (Test-Header (Mutate $header 'If(Request.QueryString("q"), String.Empty).Trim()' 'Convert.ToString(Request.QueryString("q")).Trim()' 'M08')) 'M08 Convert.ToString di Nothing (errore senza q)'
    Detected (Test-Master (Mutate $master '?v=20261204-mobile-nav-flow-1a' '?v=20261122-price-states-1b' 'M07')) 'M07 versione invariata'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $hj = "(function(){var h=document.querySelector('header').getBoundingClientRect();return JSON.stringify({y:Math.round(scrollY),top:Math.round(h.top),bottom:Math.round(h.bottom),pos:getComputedStyle(document.querySelector('header')).position,st:document.querySelector('header').getAttribute('style'),open:document.body.classList.contains('ks-catalog-filters-open')})})()"
    # Ricerca, menu e carrello dell'intestazione colpiti davvero (elementFromPoint) e dentro lo schermo.
    $hitsJs = @'
(function(){var sel=['header button.mobile-button','header .nav-icon .nav-cart a','#tbCercaMobile, #tbCerca'];
 var out=[];sel.forEach(function(s){var e=[].slice.call(document.querySelectorAll(s)).filter(function(x){var r=x.getBoundingClientRect();return r.width>0&&r.height>0})[0];
 if(!e){out.push('none:'+s);return}var r=e.getBoundingClientRect();var hit=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
 if(r.top<0||r.bottom>innerHeight||!(hit&&(hit===e||e.contains(hit)||hit.contains(e))))out.push('miss:'+s+'@'+Math.round(r.top));});return out.join(' ')})()
'@
    function Wait-Js($b, [string]$js, [int]$sec = 20) { $t = (Get-Date).AddSeconds($sec); do { Start-Sleep -Milliseconds 500; $v = [string](Invoke-KsJs $b $js) } while ($v -ne 'true' -and (Get-Date) -lt $t); Start-Sleep -Milliseconds 800 }
    function Scroll-To($b, [int]$y) { $null = Invoke-KsJs $b "window.scrollTo({top:$y,behavior:'instant'});1"; Start-Sleep -Milliseconds 700 }
    function Header($b) { return ([string](Invoke-KsJs $b $hj) | ConvertFrom-Json) }
    function Open-Filters($b) { return [string](Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button,a')).filter(function(e){var r=e.getBoundingClientRect();return /Filtri/.test(e.textContent)&&r.height>0&&r.width>0})[0];if(!b)return 'nobutton';b.click();return 'ok'})()") }
    $panelTopJs = "(function(){var p=document.getElementById('ksCatalogFiltersPanel');var x=p.querySelector('.canvas-header .icon-close, .canvas-header [data-bs-dismiss], .canvas-header button');var r=x.getBoundingClientRect();var h=document.querySelector('header');var hr=h.getBoundingClientRect();h.inert=false;var hit=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);var t=p.querySelector('.canvas-header');var tr=t.getBoundingClientRect();var hit2=document.elementFromPoint(tr.left+20,tr.top+tr.height/2);return (hit&&p.contains(hit)&&hit2&&p.contains(hit2))?'ok':'covered:'+(hit?hit.tagName+'.'+hit.className.toString().slice(0,30):'none')+'/'+(hit2?hit2.tagName:'none')})()"
    $closeFiltersJs = "(function(){var p=document.getElementById('ksCatalogFiltersPanel');var x=p.querySelector('.canvas-header .icon-close, .canvas-header [data-bs-dismiss], .canvas-header button');if(x)x.click();return 1})()"
    function Close-Filters($b) { $null = Invoke-KsJs $b $closeFiltersJs; Start-Sleep -Milliseconds 800; $o = [string](Invoke-KsJs $b "document.body.classList.contains('ks-catalog-filters-open')+''"); Check ($o -eq 'false') ('L' + $w + ' pannello Filtri richiuso') }

    $runs = @(@(360, 740, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $true), @(1280, 900, $false))
    foreach ($s in $runs) {
        $w = $s[0]; $sticky = ($w -lt 992)
        if ($Widths -notcontains $w) { continue }
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            # Pagina in primo piano: senza, Edge rallenta i timer e il controllo ogni 250 ms del tema salta.
            $null = Invoke-KsCdp $b 'Page.bringToFront' @{}; $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
            Open-KsUrl $b ($BaseUrl + 'articoli.aspx?q=cavo') | Out-Null
            Start-Sleep -Seconds 2
            $h0 = Header $b
            $hh = $h0.bottom - $h0.top
            Check ($h0.pos -eq $(if ($sticky) { 'sticky' } else { 'relative' })) ("L$w posizione intestazione " + $h0.pos)
            $fv = [string](Invoke-KsJs $b "JSON.stringify([].slice.call(document.querySelectorAll('#tbCerca,#tbCercaMobile')).map(function(i){return i.value}))")
            Check ($fv -eq '["cavo","cavo"]') ("L$w campo di ricerca con la parola cercata " + $fv)
            # Filtri in cima alla pagina (sotto 1200 sono un pannello sopra la pagina).
            if ($w -lt 1200) {
                $null = Open-Filters $b; Start-Sleep -Milliseconds 800
                $p = [string](Invoke-KsJs $b $panelTopJs)
                Check ($p -eq 'ok') ("L$w Filtri in cima: titolo e X non coperti " + $p)
                Close-Filters $b
            }
            # Scorrimento: in giu esce, 40 px in su rientra (solo sotto 992).
            Scroll-To $b 2000
            $d = Header $b
            Scroll-To $b 1960
            $u = Header $b
            if ($sticky) {
                Check ($d.bottom -le 0) ("L$w in giu l'intestazione esce " + $d.top + '/' + $d.bottom)
                Check ($u.top -eq 0 -and $u.bottom -eq $hh) ("L$w 40 px in su rientra intera " + $u.top + '/' + $u.bottom + ' ' + $u.st + ' open=' + $u.open)
                $miss = [string](Invoke-KsJs $b $hitsJs)
                Check ($miss -eq '') ("L$w ricerca, menu e carrello toccabili dopo la risalita " + $miss)
                $null = Open-Filters $b; Start-Sleep -Milliseconds 800
                $p = [string](Invoke-KsJs $b $panelTopJs)
                Check ($p -eq 'ok') ("L$w Filtri dopo la risalita: titolo e X non coperti " + $p)
                Close-Filters $b
                # Risalita a passi di 30 px fino in cima: mai un salto (intestazione intera a ogni passo).
                Scroll-To $b 600; Scroll-To $b 560
                $bad = @()
                for ($y = 530; $y -ge 0; $y -= 30) { Scroll-To $b $y; $r = Header $b; if ($r.top -ne 0) { $bad += ('' + $r.y + ':' + $r.top) } }
                Check ($bad.Count -eq 0) ("L$w risalita fino in cima senza salto " + ($bad -join ' '))
            } else {
                Check ($d.bottom -le 0 -and $u.bottom -le 0) ("L$w computer: intestazione nel flusso come prima " + $u.top)
            }
            $ox = [int](Invoke-KsJs $b "document.documentElement.scrollWidth-innerWidth")
            Check ($ox -le 0) ("L$w nessuno scorrimento orizzontale " + $ox)
            # Vista rapida dopo una risalita: la finestra e sopra l'intestazione.
            if ($sticky) { Scroll-To $b 1400; Scroll-To $b 1360 }
            $qv = [string](Invoke-KsJs $b "(function(){var l=[].slice.call(document.querySelectorAll('.js-ks-quickview')).filter(function(e){var r=e.getBoundingClientRect();return r.width>0&&r.top>innerHeight*0.3&&r.bottom<innerHeight})[0];if(!l)return 'nolink';l.click();return 'ok'})()")
            if ($qv -eq 'ok') {
                Start-Sleep -Seconds 3
                $m = [string](Invoke-KsJs $b "(function(){var m=document.querySelector('.modal.show');if(!m)return 'noshow';var x=m.querySelector('[data-bs-dismiss=modal]');var r=x.getBoundingClientRect();var hit=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);return hit&&m.contains(hit)?'ok':'covered:'+(hit?hit.tagName+'.'+hit.className.toString().slice(0,30):'none')})()")
                Check ($m -eq 'ok') ("L$w vista rapida sopra l'intestazione " + $m)
                $null = Invoke-KsJs $b "(function(){var m=document.querySelector('.modal.show');if(m)bootstrap.Modal.getOrCreateInstance(m).hide();return 1})()"; Start-Sleep -Seconds 1
            } else { Check $false ("L$w vista rapida: collegamento non trovato " + $qv) }
            # Nuova ricerca dal campo riempito: porta alla nuova parola.
            $form = if ($w -lt 1200) { '#tbCercaMobile' } else { '#tbCerca' }
            $btn = if ($w -lt 1200) { '#btnSearchMobile' } else { '#btnSearch' }
            Scroll-To $b 0
            $null = Invoke-KsJs $b "(function(){var i=document.querySelector('$form');i.value='mouse';var b=document.querySelector('$btn');if(b){b.click()}else{i.form.submit()};return 1})()"
            Wait-Js $b "(/[?&]q=mouse/.test(location.search)&&document.readyState==='complete'&&!!document.querySelector('$form'))+''"
            $loc = [string](Invoke-KsJs $b "location.search+'|'+(document.querySelector('$form')||{}).value")
            Check ($loc -match '[?&]q=mouse' -and $loc.EndsWith('|mouse')) ("L$w nuova ricerca dal campo pieno " + $loc)
            if ($w -eq 390) {
                Open-KsUrl $b ($BaseUrl + 'articoli.aspx?q=' + [uri]::EscapeDataString('a"b&c''d')) | Out-Null
                Start-Sleep -Seconds 2
                $esc = [string](Invoke-KsJs $b "JSON.stringify({v:document.getElementById('tbCercaMobile').value,m:document.getElementById('tbCercaMobile').outerHTML.indexOf('a&quot;b&amp;c')>0})")
                Check ($esc -eq '{"v":"a\"b&c''d","m":true}') ("L$w caratteri speciali nel campo, codificati " + $esc)
                # Scheda: indice sotto l'intestazione ricomparsa, barra Acquista in basso.
                Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=21906') | Out-Null
                Wait-Js $b "(document.readyState==='complete'&&!!document.getElementById('ksPdpBuyBar')&&typeof jQuery!=='undefined')+''"; Start-Sleep -Seconds 2
                Scroll-To $b 2400; Wait-Js $b "/top: -/.test(document.querySelector('header.ks-header-ui').getAttribute('style')||'')+''" 8
                Scroll-To $b 2300; Wait-Js $b "/top: 0px/.test(document.querySelector('header.ks-header-ui').getAttribute('style')||'')+''" 8
                $pdp = [string](Invoke-KsJs $b "(function(){var h=document.querySelector('header.ks-header-ui').getBoundingClientRect();var t=document.querySelector('.ks-pdp-toc');var tr=t?t.getBoundingClientRect():null;var bb=document.getElementById('ksPdpBuyBar');var br=bb?bb.getBoundingClientRect():null;return JSON.stringify({st:document.querySelector('header.ks-header-ui').getAttribute('style'),y:Math.round(scrollY),h:Math.round(h.bottom),toc:tr?Math.round(tr.top):-1,bar:br?Math.round(br.bottom-innerHeight):99})})()") | ConvertFrom-Json
                Check ($pdp.toc -ge ($pdp.h - 1) -and [math]::Abs($pdp.bar) -le 1) ("L$w scheda: indice sotto l'intestazione e barra in basso " + ($pdp | ConvertTo-Json -Compress))
                # Maiusc+Tab nel catalogo: il focus non resta coperto dall'intestazione.
                Open-KsUrl $b ($BaseUrl + 'articoli.aspx?q=cavo') | Out-Null
                Start-Sleep -Seconds 2
                Scroll-To $b 2600
                $null = Invoke-KsJs $b "(function(){var l=[].slice.call(document.querySelectorAll('.card-product a[href]')).filter(function(e){var r=e.getBoundingClientRect();return r.top>innerHeight*0.6&&r.bottom<innerHeight})[0];if(l)l.focus();return 1})()"
                $cov = @()
                for ($k = 0; $k -lt 25; $k++) {
                    $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = 'Tab'; code = 'Tab'; windowsVirtualKeyCode = 9; modifiers = 8 }
                    $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = 'Tab'; code = 'Tab'; windowsVirtualKeyCode = 9; modifiers = 8 }
                    Start-Sleep -Milliseconds 700
                    $c = [string](Invoke-KsJs $b "(function(){var e=document.activeElement;if(!e||e===document.body||e.closest('header'))return '';var r=e.getBoundingClientRect();if(r.height===0)return '';var h=document.querySelector('header').getBoundingClientRect();return (r.bottom<=h.bottom+1&&h.bottom>0)?(e.tagName+'@'+Math.round(r.top)+'<'+Math.round(h.bottom)):''})()")
                    if ($c) { $cov += $c }
                }
                Check ($cov.Count -eq 0) ("L$w Maiusc+Tab: focus mai interamente sotto l'intestazione " + ($cov -join ' '))
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'MOBILE_NAV_FLOW_1A_PASS'
