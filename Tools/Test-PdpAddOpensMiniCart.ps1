[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB con il server vero del carrello (carrello anonimo di prova, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    [int]$ArticleId = 13473,
    [int]$BundleArticleId = 20033
)

# PDP-ADD-OPENS-MINICART-1A - dopo "Acquista" della scheda prodotto si apre il carrello laterale (05/12/2026).
# cart_add scrive un segnale dedicato (ks_cart_feedback_open = main | bundle) solo per l'aumento dalla scheda dello stesso
# articolo (quantita assoluta) e per il bundle riuscito che torna alla scheda; il master lo traduce nell'attributo
# data-ks-cart-feedback-open del messaggio solo su articolo.aspx e lo toglie a ogni richiesta; keepstore-cart-state.js apre
# il cassetto alla load, dopo il ripristino dello scroll, chiude il messaggio solo a cassetto aperto (shown.bs.offcanvas),
# scrive la conferma nel cassetto e alla chiusura restituisce il fuoco; mai su una pagina ripresa dalla cronologia.
# Dopo un'aggiunta riuscita il ritorno perde cartfeedback (messaggio rosso di un tentativo precedente).
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser. Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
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
$a = [string][char]0x00E0
$titleAdded = 'Prodotto aggiunto al carrello'
$titleMulti = 'Prodotti aggiunti al carrello'
$titleUnchanged = 'Gi' + $a + ' nel carrello'
$openSet = 'If setAbsoluteQuantity AndAlso IsPdpReturnFor(cartReturnUrl, result.ArticleId) Then Session(CartFeedbackOpenKey) = "main"'

function Test-CartAdd([string]$vb) {
    $handle = Get-Block $vb 'Private Sub HandleStandardAction(' "`n    End Sub"
    $bundle = Get-Block $vb 'Private Sub HandleBundleAction(' "`n    End Sub"
    $store = Get-Block $vb 'Private Sub StoreStandardFeedback(' "`n    End Sub"
    $clear = Get-Block $vb 'Private Sub ClearCartFeedbackSession(' "`n    End Sub"
    $ifUp = $store.IndexOf('If result.Quantity > result.PreviousQuantity Then')
    $ifDown = $store.IndexOf('ElseIf result.Quantity < result.PreviousQuantity Then')
    if ($ifUp -lt 0 -or $ifDown -le $ifUp) { return $false }
    $up = $store.Substring($ifUp, $ifDown - $ifUp)
    return ($vb.Contains('Private Const CartFeedbackOpenKey As String = "ks_cart_feedback_open"') -and
        $handle.Contains("StoreStandardFeedback(result, cartReturnUrl, setAbsoluteQuantity)`n        RedirectAfterPost(WithoutCartFailureFlag(cartReturnUrl))") -and
        $up.Contains('StoreSingleFeedback(result, "single")') -and $up.Contains($openSet) -and
        -not $store.Substring($ifDown).Contains('CartFeedbackOpenKey') -and
        ([regex]::Matches($vb, 'Session\(CartFeedbackOpenKey\) = ')).Count -eq 2 -and
        $bundle.Contains("If IsPdpReturnUrl(cartReturnUrl) Then`n            Session(CartFeedbackOpenKey) = `"bundle`"`n        Else`n            Session.Remove(CartFeedbackOpenKey)`n        End If`n        RedirectAfterPost(WithoutCartFailureFlag(cartReturnUrl))") -and
        $clear.Contains('Session.Remove(CartFeedbackOpenKey)'))
}
function Test-Master([string]$vb) {
    $bind = Get-Block $vb 'Private Sub BindCartFeedback(' "`n    End Sub"
    $clear = Get-Block $vb 'Private Sub ClearCartFeedbackSession(' "`n    End Sub"
    $remove = $bind.IndexOf('panel.Attributes.Remove("data-ks-cart-feedback-open")')
    $try = $bind.IndexOf("`n        Try`n")
    $visible = $bind.IndexOf('panel.Visible = True')
    $set = $bind.IndexOf('panel.Attributes("data-ks-cart-feedback-open") = openOrigin')
    return ($vb.Contains('Private Const CartFeedbackOpenKey As String = "ks_cart_feedback_open"') -and
        $remove -ge 0 -and $try -gt $remove -and $visible -gt $try -and $set -gt $visible -and
        $bind.Contains('If ((openOrigin = "main" AndAlso kind = "single") OrElse (openOrigin = "bundle" AndAlso kind = "multi")) AndAlso') -and
        $bind.Contains('String.Equals(VirtualPathUtility.GetFileName(Request.FilePath), "articolo.aspx", StringComparison.OrdinalIgnoreCase) Then') -and
        $clear.Contains('Session.Remove(CartFeedbackOpenKey)'))
}
function Test-Js([string]$js) {
    $init = Get-Block $js 'function initCartFeedbackToast() {' "`n  }"
    $open = Get-Block $js 'function openFeedbackMiniCart() {' "`n  }`n"
    $shown = Get-Block $open 'function onShown() {' "`n    }"
    $listen = $open.IndexOf("canvas.addEventListener('shown.bs.offcanvas', onShown);`n    window.bootstrap.Offcanvas.getOrCreateInstance(canvas).show();")
    return ($init.Contains("feedbackOpenOrigin = (origin === 'main' || origin === 'bundle') && !historyRestored() ? origin : '';") -and
        $listen -ge 0 -and $shown.Contains('dismissToast(toast);') -and
        ([regex]::Matches($open, 'dismissToast\(')).Count -eq 1 -and
        $shown.Contains('status.textContent = message;') -and $shown.Contains("canvas.addEventListener('hidden.bs.offcanvas', onHidden);") -and
        $open.Contains("if (!canvas.classList.contains('showing') && !canvas.classList.contains('show')) {") -and
        $open.Contains("toast.classList.contains('is-dismissed')") -and
        $js.Contains("restoreCartReturnScroll(openFeedbackMiniCart);"))
}
# Le due funzioni di cart_add compilate e provate con casi esatti.
$script:helperSeq = 0
function Test-Helpers([string]$vb) {
    $strip = Get-Block $vb 'Private Shared Function WithoutCartFailureFlag(' "`n    End Function"
    $pdp = Get-Block $vb 'Private Shared Function IsPdpReturnUrl(' "`n    End Function"
    if ($strip -eq '' -or $pdp -eq '') { return $false }
    $script:helperSeq++
    $name = 'KsPdpOpenHelpers' + $script:helperSeq
    $src = "Imports System`nImports System.Web`nImports System.Collections.Generic`nPublic Class $name`n" + ($strip -replace 'Private Shared', 'Public Shared') + "`n" + ($pdp -replace 'Private Shared', 'Public Shared') + "`nEnd Class`n"
    Add-Type -TypeDefinition $src -Language VisualBasic -ReferencedAssemblies 'System.Web'
    $t = [type]$name
    $cases = @(
        @('/articolo.aspx?id=5&cartfeedback=not-added', '/articolo.aspx?id=5'),
        @('/articolo.aspx?cartfeedback=not-added&id=5&TCid=3', '/articolo.aspx?id=5&TCid=3'),
        @('/articolo.aspx?id=5&CartFeedback=x&TCid=3', '/articolo.aspx?id=5&TCid=3'),
        @('/articolo.aspx?cartfeedback=not-added', '/articolo.aspx'),
        @('/articolo.aspx?id=5&cartfeedbackx=1', '/articolo.aspx?id=5&cartfeedbackx=1'),
        @('/articolo.aspx?id=5', '/articolo.aspx?id=5'),
        @('/articoli.aspx', '/articoli.aspx'))
    foreach ($c in $cases) { if ($t::WithoutCartFailureFlag($c[0]) -ne $c[1]) { return $false } }
    $pdpCases = @(@('/articolo.aspx?id=5', $true), @('/Articolo.aspx', $true), @('/sub/articolo.aspx?id=1', $true),
        @('/articoli.aspx?id=5', $false), @('/carrello.aspx', $false), @('', $false))
    foreach ($c in $pdpCases) { if ($t::IsPdpReturnUrl($c[0]) -ne $c[1]) { return $false } }
    return $true
}

$cartAdd = Read-Repo 'cart_add.aspx.vb'
$master = Read-Repo 'Page.master.vb'
$js = Read-Repo 'Public\assets\keepstore\js\keepstore-cart-state.js'
$masterPage = Read-Repo 'Page.master'
Check (Test-CartAdd $cartAdd) 'S01 cart_add: segnale main solo per aumento con quantita assoluta e ritorno alla stessa scheda, bundle solo con ritorno alla scheda, pulizia, ritorno senza cartfeedback'
Check (Test-Helpers $cartAdd) 'S02 WithoutCartFailureFlag e IsPdpReturnUrl: casi esatti'
Check (Test-Master $master) 'S03 master: attributo tolto a ogni richiesta, scritto solo per main+single o bundle+multi su articolo.aspx'
Check (Test-Js $js) 'S04 script: niente apertura dalla cronologia, gestore shown prima di show(), messaggio chiuso solo a cassetto aperto, apertura dopo lo scroll'
Check ($masterPage.Contains('keepstore-cart-state.js") %>?v=20261205-pdp-minicart-1a"')) 'S05 versione dello script nel master'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-CartAdd (Mutate $cartAdd 'StoreSingleFeedback(result, "unchanged")' ('StoreSingleFeedback(result, "unchanged")' + "`n            Session(CartFeedbackOpenKey) = `"main`"") 'M01')) 'M01 segnale anche per quantita uguale'
    Detected (Test-Js (Mutate $js ' && !historyRestored() ? origin' ' ? origin' 'M02')) 'M02 apertura anche dalla cronologia'
    Detected (Test-Js (Mutate (Mutate $js "      canvas.removeEventListener('shown.bs.offcanvas', onShown);`n      dismissToast(toast);" "      canvas.removeEventListener('shown.bs.offcanvas', onShown);" 'M03a') "    canvas.addEventListener('shown.bs.offcanvas', onShown);`n" "    dismissToast(toast);`n    canvas.addEventListener('shown.bs.offcanvas', onShown);`n" 'M03b')) 'M03 messaggio chiuso prima di shown'
    Detected (Test-Master (Mutate $master '            panel.Attributes.Remove("data-ks-cart-feedback-open")' '' 'M04')) 'M04 attributo non tolto a ogni richiesta'
    Detected (Test-Helpers (Mutate $cartAdd '"cartfeedback", StringComparison.OrdinalIgnoreCase) Then Continue For' '"cartfeedback-x", StringComparison.OrdinalIgnoreCase) Then Continue For' 'M05')) 'M05 cartfeedback non tolto'
}

if ($Lab) {
    $before = $failures.Count
    function Lab-Text([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $LabSite $relativePath)) -replace "`r`n", "`n") }
    Check ((Lab-Text 'cart_add.aspx.vb') -eq $cartAdd) 'L00 LAB cart_add.aspx.vb uguale al repository'
    Check ((Lab-Text 'Public\assets\keepstore\js\keepstore-cart-state.js') -eq $js) 'L00 LAB keepstore-cart-state.js uguale al repository'
    Check ((Lab-Text 'Page.master') -eq $masterPage) 'L00 LAB Page.master uguale al repository'
    $labMaster = Lab-Text 'Page.master.vb'
    foreach ($blockStart in @('Private Sub BindCartFeedback(', 'Private Sub ClearCartFeedbackSession(')) {
        Check ((Get-Block $labMaster $blockStart "`n    End Sub") -eq (Get-Block $master $blockStart "`n    End Sub")) ('L00 LAB ' + $blockStart + ' uguale al repository')
    }
    if ($failures.Count -gt $before) { throw ('LAB_NOT_SYNCED: ' + (($failures | Select-Object -Skip $before) -join '; ')) }

    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Invoke-Mouse($b, [string]$selector) {
        $pos = [string](Invoke-KsJs $b ('(function(){var e=document.querySelector(' + (ConvertTo-Json $selector -Compress) + ');if(!e)return "";var r=e.getBoundingClientRect();if(r.bottom<0||r.top>innerHeight){e.scrollIntoView({block:"center",behavior:"instant"});r=e.getBoundingClientRect();}return Math.round(r.left+r.width/2)+","+Math.round(r.top+r.height/2);})()'))
        if ($pos -eq '') { throw ('ELEMENT_NOT_FOUND: ' + $selector) }
        $xy = $pos.Split(',')
        $script:lastClickY = [int](Invoke-KsJs $b 'Math.round(scrollY)')
        foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[0]; y = [int]$xy[1]; button = 'left'; clickCount = 1 } }
    }
    function Press-Escape($b) {
        foreach ($t in @('keyDown', 'keyUp')) { $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = $t; key = 'Escape'; code = 'Escape'; windowsVirtualKeyCode = 27 } }
    }
    function Open-Page($b, [string]$path) { Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 1500 }
    function Wait-NewPage($b) {
        for ($i = 0; $i -lt 80; $i++) {
            Start-Sleep -Milliseconds 250
            try { if ([string](Invoke-KsJs $b "(window.__ksMark?'old':document.readyState)") -eq 'complete') { Start-Sleep -Milliseconds 600; return } } catch { }
        }
        throw ('TIMEOUT_NEW_PAGE ' + $script:labStep + ' ' + [string](Invoke-KsJs $b "(function(){var e=document.querySelector('.ks-pdp-buybar__cta');if(!e)return location.href;var r=e.getBoundingClientRect(),h=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);return location.href+' dis='+e.disabled+' busy='+e.getAttribute('aria-busy')+' hit='+(h?(h.id+'.'+h.className):'')+' top='+Math.round(r.top)+' bot='+Math.round(r.bottom)+' ih='+innerHeight+' vv='+(window.visualViewport?Math.round(visualViewport.height):0)+' y='+Math.round(scrollY)+' canvas='+document.getElementById('ksMiniCartCanvas').className})()"))
    }
    $stateJs = "(function(){var c=document.getElementById('ksMiniCartCanvas'),t=document.querySelector('[data-ks-cart-feedback]'),s=c&&c.querySelector('[data-ks-mini-quantity-status]'),a=document.activeElement,f=document.querySelector('#MainContent_pnlPdpCartFailure,[id`$=pnlPdpCartFailure]');" +
        "function x(n){var e=t&&t.querySelector(n);return e?e.textContent.replace(/\s+/g,' ').trim():''}" +
        "var rows=[].slice.call(c?c.querySelectorAll('[data-ks-mini-quantity]'):[]).map(function(w){return w.getAttribute('data-ks-id')+'|'+w.getAttribute('data-ks-tcid')+'|'+w.getAttribute('data-ks-quantity')});" +
        "return JSON.stringify({open:!!(c&&c.classList.contains('show')),toast:!!t,toastOpen:!!(t&&!t.classList.contains('is-dismissed')&&!t.hidden),attr:t?(t.getAttribute('data-ks-cart-feedback-open')||''):'',title:x('.ks-cart-feedback-toast__title')," +
        "status:s?s.textContent.trim():'',statusState:s?(s.getAttribute('data-state')||''):'',focus:a?((a.id||'')+'.'+(typeof a.className==='string'?a.className:'')):'',rows:rows,y:Math.round(scrollY),failure:!!f,path:location.pathname+location.search,rs:document.readyState,diag:window.__ksDiag||[],ss:sessionStorage.getItem('KeepStore:CartReturnScroll')})})()"
    function Get-State($b) { return ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json }
    function Wait-Drawer($b) {
        for ($i = 0; $i -lt 60; $i++) { $s = Get-State $b; if ($s.open -and -not $s.toastOpen) { Start-Sleep -Milliseconds 300; $script:drawerWait = $i; return (Get-State $b) }; Start-Sleep -Milliseconds 250 }
        $script:drawerWait = -1
        return (Get-State $b)
    }
    function Clear-Cart($b) {
        Open-Page $b 'carrello.aspx'
        $null = Invoke-KsJs $b "(function(){window.__ksMark=1;var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        Start-Sleep -Seconds 3
    }
    function Pdp-Click($b, [string]$url, [int]$qty, [string]$selector, [int]$scrollTo) {
        $null = Invoke-KsCdp $b 'Page.bringToFront'
        Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b ("(function(){var i=document.getElementById('MainContent_txtQty');if(i)i.value='" + $qty + "';var st=document.createElement('style');st.textContent='.ks-pdp-buybar{animation:none!important}';document.head.appendChild(st);window.scrollTo({top:" + $scrollTo + ",behavior:'instant'});return 1})()")
        Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b '(function(){window.__ksMark=1;return 1})()'
        $script:lastClickY = -1
        $script:labStep = $selector + ' qty ' + $qty + ' ' + $url + ' ' + [string](Invoke-KsJs $b "(function(){var e=document.querySelector('.ks-pdp-buybar');return 'y='+Math.round(scrollY)+' bar='+(e?!e.hidden:'none')+' rs='+document.readyState})()")
        Invoke-Mouse $b $selector
        $script:clickY = $script:lastClickY
        Wait-NewPage $b
    }
    $row = [string]$ArticleId + '|-1|'
    $pdp = $BaseUrl + 'articolo.aspx?id=' + $ArticleId

    foreach ($size in @(@{ w = 1280; h = 900; m = $false }, @{ w = 390; h = 844; m = $true })) {
        $tag = [string]$size.w
        $b = if ($size.m) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $size.w -Height $size.h -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $size.w -Height $size.h }
        try {
            # Pagina in primo piano: in una scheda nascosta requestAnimationFrame non gira (ripristino dello scroll e apertura).
            $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
            $null = Invoke-KsCdp $b 'Page.bringToFront'
            $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "window.__ksDiag=[];window.addEventListener('error',function(e){window.__ksDiag.push('err:'+e.message)});window.addEventListener('load',function(){window.__ksDiag.push('load:'+Math.round(performance.now()))});try{window.__ksDiag.push('nav:'+performance.getEntriesByType('navigation')[0].type)}catch(x){}" }
            Clear-Cart $b
            # L01 "Acquista" (clic vero, pagina scorsa): cassetto aperto, riga giusta, conferma, messaggio chiuso, fuoco su Chiudi, scroll conservato.
            Pdp-Click $b $pdp 1 '#MainContent_btnAddToCart' 0
            $s = Wait-Drawer $b
            Check ($s.open -and -not $s.toastOpen -and $s.attr -eq 'main' -and $s.title -eq $titleAdded -and $s.status -eq $titleAdded -and $s.statusState -eq 'saved' -and
                $s.focus -match 'ks-mini-cart-close' -and ($s.rows -contains ($row + '1')) -and $s.path -eq ('/articolo.aspx?id=' + $ArticleId)) ('L01 ' + $tag + ' Acquista apre il cassetto (' + ($s | ConvertTo-Json -Compress) + ')')
            # L02 Esc: cassetto chiuso, conferma svuotata, fuoco sul pulsante della scheda o della barra.
            Press-Escape $b; Start-Sleep -Milliseconds 900; $s = Get-State $b
            Check (-not $s.open -and $s.status -eq '' -and ($s.focus -match 'MainContent_btnAddToCart' -or $s.focus -match 'ks-pdp-buybar__cta')) ('L02 ' + $tag + ' Esc restituisce il fuoco (' + $s.focus + ')')
            # L03 ricarica: niente cassetto ne messaggio.
            Open-KsUrl $b $pdp | Out-Null; Start-Sleep -Milliseconds 2500; $s = Get-State $b
            Check (-not $s.open -and -not $s.toast) ('L03 ' + $tag + ' pagina riaperta senza cassetto')
            # L04 quantita uguale: "Gia nel carrello" senza cassetto.
            Pdp-Click $b $pdp 1 '#MainContent_btnAddToCart' 0; Start-Sleep -Milliseconds 2000; $s = Get-State $b
            Check (-not $s.open -and $s.toastOpen -and $s.title -eq $titleUnchanged -and $s.attr -eq '') ('L04 ' + $tag + ' quantita uguale senza cassetto (' + $s.title + ')')
            # L05 aumento con la pagina scorsa: cassetto con 3 pezzi, scroll conservato.
            Pdp-Click $b $pdp 3 '#MainContent_btnAddToCart' 300
            $before = $script:clickY
            $s = Wait-Drawer $b
            Check ($s.open -and ($s.rows -contains ($row + '3')) -and [Math]::Abs($s.y - $before) -le 2 -and $before -gt 0) ('L05 ' + $tag + ' 1->3 cassetto con 3 pezzi, scroll conservato (' + ($s | ConvertTo-Json -Compress) + ', y al clic ' + $before + ', attesa ' + $script:drawerWait + ')')
            Press-Escape $b; Start-Sleep -Milliseconds 900
            # L06 diminuzione: riga sotto la quantita, niente cassetto.
            Pdp-Click $b $pdp 2 '#MainContent_btnAddToCart' 0; Start-Sleep -Milliseconds 2000; $s = Get-State $b
            Check (-not $s.open -and -not $s.toast) ('L06 ' + $tag + ' diminuzione senza cassetto')
            # L07 indietro dalla cronologia dopo un'aggiunta: niente cassetto.
            Pdp-Click $b $pdp 3 '#MainContent_btnAddToCart' 0; $s = Wait-Drawer $b
            Press-Escape $b; Start-Sleep -Milliseconds 900
            Open-Page $b 'default.aspx'
            $null = Invoke-KsJs $b '(function(){history.back();return 1})()'; Start-Sleep -Milliseconds 3000; $s = Get-State $b
            Check ($s.path -eq ('/articolo.aspx?id=' + $ArticleId) -and -not $s.open) ('L07 ' + $tag + ' indietro senza cassetto (' + $s.path + ', open ' + $s.open + ')')
            # L08 apertura annullata (show.bs.offcanvas con preventDefault): il messaggio resta.
            $sid = (Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "document.addEventListener('show.bs.offcanvas',function(e){try{if(sessionStorage.getItem('ksTestCancelOffcanvas')==='1')e.preventDefault();}catch(x){}},true);" }).identifier
            $null = Invoke-KsJs $b "(function(){sessionStorage.setItem('ksTestCancelOffcanvas','1');return 1})()"
            Pdp-Click $b $pdp 4 '#MainContent_btnAddToCart' 0; Start-Sleep -Milliseconds 2500; $s = Get-State $b
            Check (-not $s.open -and $s.toastOpen -and $s.attr -eq 'main' -and $s.status -eq '') ('L08 ' + $tag + ' apertura annullata: messaggio resta (' + ($s | ConvertTo-Json -Compress) + ')')
            $null = Invoke-KsJs $b "(function(){sessionStorage.removeItem('ksTestCancelOffcanvas');return 1})()"
            $null = Invoke-KsCdp $b 'Page.removeScriptToEvaluateOnNewDocument' @{ identifier = $sid }
            # L09 fallimento precedente nell'indirizzo: dopo il successo niente messaggio rosso, cassetto aperto.
            Pdp-Click $b ($pdp + '&cartfeedback=not-added') 5 '#MainContent_btnAddToCart' 0; $s = Wait-Drawer $b
            Check ($s.open -and -not $s.failure -and $s.path -eq ('/articolo.aspx?id=' + $ArticleId)) ('L09 ' + $tag + ' successo dopo un fallimento (' + $s.path + ', failure ' + $s.failure + ')')
            Press-Escape $b; Start-Sleep -Milliseconds 900
            if ($size.m) {
                # L10 barra del telefono: pagina scorsa in fondo, "Acquista" della barra apre il cassetto, Esc torna alla barra.
                Pdp-Click $b $pdp 6 '.ks-pdp-buybar__cta' 2600; $s = Wait-Drawer $b
                Check ($s.open -and ($s.rows -contains ($row + '6'))) ('L10 ' + $tag + ' barra del telefono apre il cassetto (' + ($s | ConvertTo-Json -Compress) + ', attesa ' + $script:drawerWait + ')')
                Press-Escape $b; Start-Sleep -Milliseconds 900; $s = Get-State $b
                Check ($s.focus -match 'ks-pdp-buybar__cta|MainContent_btnAddToCart') ('L11 ' + $tag + ' fuoco dopo la barra (' + $s.focus + ')')
            } else {
                # L10 "Acquista tutti": cassetto con il titolo del bundle, Esc torna al pulsante del bundle o della scheda.
                $bundleUrl = $BaseUrl + 'articolo.aspx?id=' + $BundleArticleId
                Open-KsUrl $b $bundleUrl | Out-Null; Start-Sleep -Milliseconds 1500
                if ([string](Invoke-KsJs $b "(document.getElementById('MainContent_btnBundleAddToCart')?'y':'n')") -ne 'y') { throw 'NO_BUNDLE_BUTTON on ' + $BundleArticleId }
                Pdp-Click $b $bundleUrl 1 '#MainContent_btnBundleAddToCart' 0; $s = Wait-Drawer $b
                Check ($s.open -and $s.attr -eq 'bundle' -and $s.status -eq $titleMulti) ('L10 ' + $tag + ' bundle apre il cassetto (' + ($s | ConvertTo-Json -Compress) + ', attesa ' + $script:drawerWait + ')')
                Press-Escape $b; Start-Sleep -Milliseconds 900; $s = Get-State $b
                Check ($s.focus -match 'MainContent_btnBundleAddToCart|MainContent_btnAddToCart') ('L11 ' + $tag + ' fuoco dopo il bundle (' + $s.focus + ')')
            }
            # L12 fuori dalla scheda (cart-add nativo dal catalogo): messaggio senza cassetto.
            Open-Page $b 'articoli.aspx'
            $action = [string](Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /operation=cart-add/.test(decodeURIComponent(x.value||''))})[0];return b?b.value:''})()")
            if ($action -eq '') { throw 'NO_NATIVE_CART_ADD_BUTTON' }
            $null = Invoke-KsJs $b ('(function(v){window.__ksMark=1;var f=document.getElementById("ksNativeCartForm");var h=document.createElement("input");h.type="hidden";h.name="ksCartAction";h.value=v;f.appendChild(h);f.submit();return 1})(' + (ConvertTo-Json $action -Compress) + ')')
            Wait-NewPage $b; Start-Sleep -Milliseconds 1500; $s = Get-State $b
            Check ($s.toast -and -not $s.open -and $s.attr -eq '') ('L12 ' + $tag + ' catalogo nativo: messaggio senza cassetto (' + $s.title + ')')
        } finally {
            try { Clear-Cart $b } catch { }
            Stop-KsBrowser $b
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('PDP_ADD_OPENS_MINICART_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('PDP_ADD_OPENS_MINICART_PASS checks=' + $passes)
