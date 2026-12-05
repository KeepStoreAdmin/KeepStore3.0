[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB con il server vero del carrello (carrello anonimo di prova, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$CatalogPath = 'articoli.aspx',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
)

# SIDECART-FEEDBACK-1A - il messaggio del carrello dice cio che e successo alla quantita (05/12/2026).
# cart_add confronta la quantita finale con quella precedente della stessa variante (letta dal servizio nella stessa
# transazione): aumento = "Prodotto aggiunto al carrello", diminuzione = "Quantita aggiornata" (sulla scheda dello stesso
# articolo la riga sotto la quantita, come aggiungi.aspx), uguale = "Gia nel carrello". Le richieste fetch del cassetto
# (Sec-Fetch-Mode diverso da navigate) non lasciano messaggi per la pagina successiva. Il messaggio vecchio si svuota
# appena l'intento e acquisito. Parte sorgente con mutazioni (sempre); parte -Lab con il browser. Solo ASCII (PS 5.1).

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
$titleUpdated = 'Quantit' + $a + ' aggiornata'
$titleUnchanged = 'Gi' + $a + ' nel carrello'

function Test-Service([string]$vb) {
    $result = Get-Block $vb 'Public Class CartStandardMutationResult' 'End Class'
    $single = Get-Block $vb 'Private Function MutateStandardProduct(' "`n    End Function"
    $batch = Get-Block $vb 'confirmedItems.Add(New CartStandardMutationResult With {' '})'
    return ($result.Contains('Public Property PreviousQuantity As Decimal') -and
        $single.Contains('.PreviousQuantity = SumQuantities(existing),') -and
        $batch.Contains('.PreviousQuantity = SumQuantities(plan.ExistingRows),'))
}
function Test-CartAdd([string]$vb) {
    $handle = Get-Block $vb 'Private Sub HandleStandardAction(' "`n    End Sub"
    $store = Get-Block $vb 'Private Sub StoreStandardFeedback(' "`n    End Sub"
    $nav = Get-Block $vb 'Private Function IsNavigationRequest(' "`n    End Function"
    $acquire = $handle.IndexOf('If Not TryAcquireIntent(requestId, operationType, payload, cartReturnUrl, articleId, tcId) Then Return')
    $clear = $handle.IndexOf('ClearCartFeedbackSession()')
    $mutate = $handle.IndexOf('result = CartMutationService.')
    $ifUp = $store.IndexOf('If result.Quantity > result.PreviousQuantity Then')
    $ifDown = $store.IndexOf('ElseIf result.Quantity < result.PreviousQuantity Then')
    return ($acquire -ge 0 -and $clear -gt $acquire -and $mutate -gt $clear -and
        $handle.Contains('StoreStandardFeedback(result, cartReturnUrl, setAbsoluteQuantity)') -and -not $vb.Contains('StoreSingleFeedback(result)') -and
        $store.StartsWith('Private Sub StoreStandardFeedback(') -and $store.Contains('If Not IsNavigationRequest() Then Return') -and
        $ifUp -ge 0 -and $ifDown -gt $ifUp -and
        $store.Substring($ifUp, $ifDown - $ifUp).Contains('StoreSingleFeedback(result, "single")') -and
        $store.Substring($ifDown).Contains('IsPdpReturnFor(cartReturnUrl, result.ArticleId)') -and
        $store.Substring($ifDown).Contains('StoreSingleFeedback(result, "updated")') -and
        $store.Substring($ifDown).Contains('StoreSingleFeedback(result, "unchanged")') -and
        $nav.Contains('Request.Headers("Sec-Fetch-Mode")') -and $nav.Contains('"navigate"'))
}
function Test-Master([string]$vb) {
    $bind = Get-Block $vb 'Private Sub BindCartFeedback(' "`n    End Sub"
    return ($bind.Contains('If kind <> "single" AndAlso kind <> "multi" AndAlso kind <> "updated" AndAlso kind <> "unchanged" Then Return') -and
        $bind.Contains('If kind <> "multi" Then') -and $bind.Contains('Case "updated"') -and $bind.Contains('Case "unchanged"') -and
        $bind.Contains($titleUpdated) -and $bind.Contains($titleUnchanged) -and $bind.Contains($titleAdded) -and
        $bind.Contains('Prodotti aggiunti al carrello'))
}

$service = Read-Repo 'App_Code\CartMutationService.vb'
$cartAdd = Read-Repo 'cart_add.aspx.vb'
$master = Read-Repo 'Page.master.vb'
Check (Test-Service $service) 'S01 quantita precedente nel risultato (set e batch)'
Check (Test-CartAdd $cartAdd) 'S02 cart_add: messaggio svuotato dopo l''intento, filtro Sec-Fetch-Mode, aumento/diminuzione/uguale'
Check (Test-Master $master) 'S03 master: updated e unchanged nel ramo per articolo'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Service (Mutate $service '.PreviousQuantity = SumQuantities(existing),' '' 'M01')) 'M01 quantita precedente non valorizzata'
    Detected (Test-CartAdd (Mutate $cartAdd 'If result.Quantity > result.PreviousQuantity Then' 'If result.Quantity >= result.PreviousQuantity Then' 'M02')) 'M02 uguale trattato come aumento'
    Detected (Test-Master (Mutate $master ' AndAlso kind <> "updated"' '' 'M03')) 'M03 master scarta updated'
    Detected (Test-CartAdd (Mutate $cartAdd 'If Not IsNavigationRequest() Then Return' '' 'M04')) 'M04 filtro Sec-Fetch-Mode tolto'
    Detected (Test-CartAdd (Mutate $cartAdd 'StoreSingleFeedback(result, "single")' 'StoreSingleFeedback(result, "updated")' 'M05')) 'M05 aumento mostrato come aggiornamento'
}

if ($Lab) {
    # Il LAB deve avere i file del repository (Page.master.vb del LAB e piu vecchio: si confronta il solo blocco del messaggio).
    $before = $failures.Count
    function Lab-Text([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $LabSite $relativePath)) -replace "`r`n", "`n") }
    Check ((Lab-Text 'App_Code\CartMutationService.vb') -eq $service) 'L00 LAB CartMutationService.vb uguale al repository'
    Check ((Lab-Text 'cart_add.aspx.vb') -eq $cartAdd) 'L00 LAB cart_add.aspx.vb uguale al repository'
    $blockStart = 'Private Sub BindCartFeedback('
    Check ((Get-Block (Lab-Text 'Page.master.vb') $blockStart "`n    End Sub") -eq (Get-Block $master $blockStart "`n    End Sub")) 'L00 LAB BindCartFeedback uguale al repository'
    if ($failures.Count -gt $before) { throw ('LAB_NOT_SYNCED: ' + (($failures | Select-Object -Skip $before) -join '; ')) }

    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Invoke-Mouse($b, [string]$selector) {
        $pos = [string](Invoke-KsJs $b ('(function(){var e=document.querySelector(' + (ConvertTo-Json $selector -Compress) + ');if(!e)return "";e.scrollIntoView({block:"center"});var r=e.getBoundingClientRect();return Math.round(r.left+r.width/2)+","+Math.round(r.top+r.height/2);})()'))
        if ($pos -eq '') { throw ('ELEMENT_NOT_FOUND: ' + $selector) }
        $xy = $pos.Split(',')
        foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$xy[0]; y = [int]$xy[1]; button = 'left'; clickCount = 1 } }
    }
    function Open-Page($b, [string]$path) { Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 1500 }
    # Attesa di una pagina nuova dopo un invio: il segno sulla finestra sparisce solo con un documento nuovo.
    function Wait-NewPage($b) {
        for ($i = 0; $i -lt 80; $i++) {
            Start-Sleep -Milliseconds 250
            try { if ([string](Invoke-KsJs $b "(window.__ksMark?'old':document.readyState)") -eq 'complete') { Start-Sleep -Milliseconds 800; return } } catch { }
        }
        throw 'TIMEOUT_NEW_PAGE'
    }
    # Invio nativo del modulo del carrello (come senza script): navigazione vera, Sec-Fetch-Mode navigate.
    function Submit-Native($b, [string]$actionValue, [string]$fieldName, [string]$fieldValue) {
        $js = '(function(v,n,q){window.__ksMark=1;var f=document.getElementById("ksNativeCartForm");if(n){var t=document.getElementsByName(n)[0];if(!t)return "nofield";t.value=q;}var h=document.createElement("input");h.type="hidden";h.name="ksCartAction";h.value=v;f.appendChild(h);f.submit();return "ok";})(' +
            (ConvertTo-Json $actionValue -Compress) + ',' + (ConvertTo-Json $fieldName -Compress) + ',' + (ConvertTo-Json $fieldValue -Compress) + ')'
        $r = [string](Invoke-KsJs $b $js)
        if ($r -ne 'ok') { throw ('NATIVE_SUBMIT_FAILED ' + $r) }
        Wait-NewPage $b
    }
    function Get-Toast($b) {
        return ([string](Invoke-KsJs $b "(function(){var t=document.getElementById('pnlCartFeedbackToast');function x(s){var e=t&&t.querySelector(s);return e?e.textContent.replace(/\s+/g,' ').trim():''}return JSON.stringify({shown:!!t,title:x('.ks-cart-feedback-toast__title'),message:x('.ks-cart-feedback-toast__message'),state:x('.ks-cart-feedback-toast__state')})})()")) | ConvertFrom-Json
    }
    function Get-ServerQty($b, [string]$id, [string]$tcid) {
        $j = [string](Invoke-KsJs $b ("fetch('cart_state_async.aspx',{credentials:'same-origin',cache:'no-store',headers:{Accept:'application/json'}}).then(function(r){return r.json()}).then(function(d){var m=(d.cart&&d.cart.items||[]).filter(function(i){return String(i.id)==='" + $id + "'&&String(i.tcid)==='" + $tcid + "'});return JSON.stringify({n:(d.cart&&d.cart.items||[]).length,qty:m.length?Number(m[0].qty):0});})"))
        return ($j | ConvertFrom-Json)
    }
    function Get-MiniAction($b, [string]$id) {
        return ([string](Invoke-KsJs $b ("(function(){var w=document.querySelector('#ksMiniCartCanvas [data-ks-mini-quantity][data-ks-id=`"" + $id + "`"]');if(!w)return '';var u=w.querySelector('[data-ks-mini-update]'),i=w.querySelector('[data-ks-mini-quantity-input]');return JSON.stringify({value:u.value,field:i.name})})()"))) | ConvertFrom-Json
    }
    function Open-Drawer($b) {
        $null = Invoke-KsJs $b "(function(){var c=document.getElementById('ksMiniCartCanvas');if(!c.classList.contains('show'))bootstrap.Offcanvas.getOrCreateInstance(c).show();return 1})()"
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 250
            $null = Invoke-KsCdp $b 'Page.captureScreenshot' @{ format = 'png'; clip = @{ x = 0; y = 0; width = 4; height = 4; scale = 1 } }
            if ([string](Invoke-KsJs $b "(function(){var r=document.getElementById('ksMiniCartCanvas').getBoundingClientRect();return r.right<=innerWidth+1&&r.left>=-1?'in':'out'})()") -eq 'in') { Start-Sleep -Milliseconds 300; return }
        }
        throw 'DRAWER_NOT_OPEN'
    }
    function Step-Mini($b, [string]$id, [string]$tcid, [int]$step, [decimal]$expected) {
        Invoke-Mouse $b ("#ksMiniCartCanvas [data-ks-mini-quantity][data-ks-id='" + $id + "'] [data-ks-mini-step='" + $step + "']")
        for ($i = 0; $i -lt 60; $i++) {
            Start-Sleep -Milliseconds 250
            if ([string](Invoke-KsJs $b ("(function(){var c=document.getElementById('ksMiniCartCanvas'),w=c.querySelector('[data-ks-mini-quantity][data-ks-id=`"" + $id + "`"]');return c.getAttribute('aria-busy')!=='true'&&w&&w.getAttribute('data-ks-quantity')==='" + $expected + "'?'ok':''})()")) -eq 'ok') { return }
        }
        throw ('TIMEOUT_MINI_STEP ' + $step)
    }
    function Clear-Cart($b) {
        Open-Page $b 'carrello.aspx'
        $null = Invoke-KsJs $b "(function(){window.__ksMark=1;var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        Start-Sleep -Seconds 3
    }
    function Pdp-Buy($b, [string]$url, [int]$qty) {
        Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b ("(function(){window.__ksMark=1;var i=document.getElementById('MainContent_txtQty');i.value='" + $qty + "';document.getElementById('MainContent_btnAddToCart').click();return 1})()")
        Wait-NewPage $b
    }
    function Get-QtyHelp($b) {
        return [string](Invoke-KsJs $b "(function(){var e=document.getElementById('MainContent_txtQty');while(e&&e.parentElement){e=e.parentElement;var h=e.querySelector('div.small.text-danger');if(h)return h.textContent.replace(/\s+/g,' ').trim();}return '?'})()")
    }

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        Clear-Cart $b
        # L01 cart-add nativo (pulsante della scheda del catalogo, come senza script): "aggiunto".
        Open-Page $b $CatalogPath
        $action = [string](Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /operation=cart-add/.test(decodeURIComponent(x.value||''))})[0];return b?b.value:''})()")
        if ($action -eq '') { throw 'NO_NATIVE_CART_ADD_BUTTON' }
        $params = [Web.HttpUtility]::ParseQueryString([Uri]::UnescapeDataString($action))
        $id = [string]$params['id']; $tc = [string]$params['tcid']; if ([string]::IsNullOrEmpty($tc) -or [int]$tc -le 0) { $tc = '-1' }
        Submit-Native $b $action '' ''
        $t = Get-Toast $b; $q = Get-ServerQty $b $id $tc
        Check ($t.title -eq $titleAdded -and $q.qty -eq 1 -and $t.state -match ' 1 pz') ('L01 cart-add nativo = aggiunto (id ' + $id + ', ' + $t.title + ', qty ' + $q.qty + ')')
        # L02 cassetto con script: "+" e "-" passano da fetch, la pagina successiva non mostra messaggi.
        Open-Page $b 'default.aspx'; Open-Drawer $b
        Step-Mini $b $id $tc 1 2
        Open-Page $b 'default.aspx'; $t = Get-Toast $b
        Check (-not $t.shown -and (Get-ServerQty $b $id $tc).qty -eq 2) ('L02 dopo "+" nel cassetto nessun messaggio differito (' + $t.title + ')')
        Open-Drawer $b
        Step-Mini $b $id $tc -1 1
        Open-Page $b 'default.aspx'; $t = Get-Toast $b
        Check (-not $t.shown -and (Get-ServerQty $b $id $tc).qty -eq 1) ('L03 dopo "-" nel cassetto nessun "aggiunto" (' + $t.title + ')')
        # L04 cassetto senza script ("Aggiorna" nativo): aumento, diminuzione, uguale.
        $m = Get-MiniAction $b $id; Submit-Native $b $m.value $m.field '3'; $t = Get-Toast $b
        Check ($t.title -eq $titleAdded -and $t.state -match ' 3 pz' -and (Get-ServerQty $b $id $tc).qty -eq 3) ('L04 Aggiorna 1->3 = aggiunto (' + $t.title + ')')
        $m = Get-MiniAction $b $id; Submit-Native $b $m.value $m.field '2'; $t = Get-Toast $b
        Check ($t.title -eq $titleUpdated -and $t.state -match ' 2 pz' -and (Get-ServerQty $b $id $tc).qty -eq 2) ('L05 Aggiorna 3->2 = quantita aggiornata (' + $t.title + ' / ' + $t.message + ')')
        $m = Get-MiniAction $b $id; Submit-Native $b $m.value $m.field '2'; $t = Get-Toast $b
        Check ($t.title -eq $titleUnchanged -and $t.state -match ' 2 pz') ('L06 Aggiorna 2->2 = gia nel carrello (' + $t.title + ')')
        Open-Page $b 'default.aspx'; $t = Get-Toast $b
        Check (-not $t.shown) 'L07 il messaggio si mostra una volta sola'
        # L08-L11 scheda prodotto: "Acquista" con la quantita.
        $pdp = $BaseUrl + 'articolo.aspx?id=' + $id + '&TCid=' + $tc
        Pdp-Buy $b $pdp 3; $t = Get-Toast $b
        Check ($t.title -eq $titleAdded -and (Get-ServerQty $b $id $tc).qty -eq 3) ('L08 scheda 2->3 = aggiunto (' + $t.title + ')')
        Pdp-Buy $b $pdp 3; $t = Get-Toast $b
        Check ($t.title -eq $titleUnchanged) ('L09 scheda 3->3 = gia nel carrello (' + $t.title + ')')
        Pdp-Buy $b $pdp 1; $t = Get-Toast $b; $help = Get-QtyHelp $b
        Check (-not $t.shown -and $help -eq ($titleUpdated + ': 1 pezzo nel carrello.') -and (Get-ServerQty $b $id $tc).qty -eq 1) ('L10 scheda 3->1 = riga sotto la quantita, nessun toast (' + $t.title + ' | ' + $help + ')')
        Pdp-Buy $b $pdp 9999; $t = Get-Toast $b
        Check (-not ($t.title -eq $titleAdded) -and (Get-ServerQty $b $id $tc).qty -eq 1) ('L11 scheda oltre la giacenza: nessun "aggiunto" (' + $t.title + ')')
    } finally {
        try { Clear-Cart $b } catch { }
        Stop-KsBrowser $b
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('CART_FEEDBACK_KIND_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('CART_FEEDBACK_KIND_PASS checks=' + $passes)
