[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipBrowser, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CART-QUANTITY-COMMA-1A. Una quantita scritta dal cliente si legge solo come numero intero da 1 a 9999 (App_Code/CartQuantityRule.vb): "1,5" nella scheda
# prodotto metteva 15 pezzi nel carrello. Prova HTTP e nel browser (Edge) sul sito LAB (https, 127.0.0.1, porta 18843): un carrello anonimo, svuotato alla fine.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$js = 'Public/assets/keepstore/js/'
$siteFiles = @('App_Code/CartQuantityRule.vb', 'cart_add.aspx.vb', 'catalog_cart_async.aspx.vb', 'articolo.aspx.vb', 'articolo.aspx', 'articoli.aspx', 'Default.aspx', 'compare.aspx',
    ($js + 'keepstore-product.js'), ($js + 'product-ui.js'), ($js + 'catalog-product-flow.js'))
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}; $repo = @{}
foreach ($f in $siteFiles) { $original[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)); $repo[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
$jar = Join-Path $tmp 'anon.txt'; $browser = $null
$wholeOnly = 'Inserisci una quantit' + [char]0x00E0 + ' intera da 1 a 9999'

function New-Id { return [Guid]::NewGuid().ToString('N') }
function Send-Cart([string]$fields) {
    $f = Join-Path $tmp ('p' + (New-Id)); [IO.File]::WriteAllText($f, ('csrfToken=' + [Uri]::EscapeDataString($script:token) + $fields + '&requestId=' + (New-Id)), $utf8)
    return (Invoke-Http '/cart_add.aspx' $jar $f '/articoli.aspx')
}
function Send-Async([string]$qty) {
    $f = Join-Path $tmp ('a' + (New-Id)); [IO.File]::WriteAllText($f, ('id=' + $script:id + '&tcid=-1&qty=' + [Uri]::EscapeDataString($qty) + '&requestId=' + [Guid]::NewGuid().ToString() + '&csrfToken=' + [Uri]::EscapeDataString($script:asyncToken)), $utf8)
    return ((& curl.exe --noproxy '*' -s -o NUL -w '%{http_code}' --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -b $jar -c $jar -H ('Origin: ' + $base) -H ('Referer: ' + $base + '/articoli.aspx') -H 'Sec-Fetch-Site: same-origin' -H 'X-Requested-With: XMLHttpRequest' --data ('@' + $f) ($base + '/catalog_cart_async.aspx')) -join '')
}
function Get-Pieces {
    $h = & curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -b $jar -c $jar -H 'Sec-Fetch-Site: same-origin' -H ('Referer: ' + $base + '/articoli.aspx') ($base + '/cart_state_async.aspx')
    $q = 0; foreach ($i in @((($h -join '') | ConvertFrom-Json).cart.items)) { if ($null -ne $i -and [int]$i.id -eq $script:id) { $q += [int]$i.qty } }
    return $q
}
function Set-Pieces([string]$text) { return (Send-Cart ('&operation=cart-set&id=' + $script:id + '&tcid=-1&qtyField=ksqty&ksqty=' + [Uri]::EscapeDataString($text))) }
function Get-ServerFailures {
    $f = New-Object Collections.Generic.List[string]
    foreach ($c in @(@('3', 3), @(' 4 ', 4), @('0005', 5), @('005', 5), @('15', 15), @('1,5', -1), @('1.5', -1), @('1.000', -1), @('1,000', -1), @('1e1', -1), @('(3)', -1), @('+3', -1), @('-2', -1), @('0', -1), @('', -1), @('due', -1), @('10000', -1))) {
        $null = Set-Pieces '2'; $r = Set-Pieces $c[0]; $q = Get-Pieces
        $want = if ($c[1] -lt 0) { 2 } else { $c[1] }
        if ($q -ne $want) { $f.Add('imposta [' + $c[0] + ']: ' + $q + ' invece di ' + $want) }
        if ($c[1] -lt 0 -and @('1,5', '1.000', '0') -contains $c[0]) {
            $p = [Net.WebUtility]::HtmlDecode((Invoke-Http $r.Location.Replace($base, '') $jar).Body)
            if (-not $p.Contains($wholeOnly)) { $f.Add('messaggio per [' + $c[0] + ']: manca quantita intera') }
        }
    }
    foreach ($c in @(@('2', 4), @('-1', 1), @('1,5', 2), @('1.5', 2), @('1.0', 2), @('1e1', 2))) {
        $null = Set-Pieces '2'; $null = Send-Cart ('&operation=cart-add&id=' + $script:id + '&tcid=-1&qty=' + [Uri]::EscapeDataString($c[0])); $q = Get-Pieces
        if ($q -ne $c[1]) { $f.Add('aggiungi [' + $c[0] + ']: ' + $q + ' invece di ' + $c[1]) }
        $null = Set-Pieces '2'; $status = Send-Async $c[0]; $q = Get-Pieces
        if ($q -ne $c[1]) { $f.Add('catalogo [' + $c[0] + ']: ' + $q + ' invece di ' + $c[1] + ' (' + $status + ')') }
    }
    # Carrello laterale senza script (campo ksMiniQty_): si va al carrello con lo stesso messaggio.
    $null = Set-Pieces '2'; $r = Send-Cart ('&operation=cart-set&id=' + $script:id + '&tcid=-1&qtyField=ksMiniQty_1&ksMiniQty_1=1%2C5'); $q = Get-Pieces
    $told = [Net.WebUtility]::HtmlDecode((Invoke-Http '/carrello.aspx' $jar).Body).Contains($wholeOnly)
    if ($q -ne 2 -or $r.Location -notmatch '/carrello\.aspx$' -or -not $told) { $f.Add('carrello laterale [1,5]: ' + $q + ' pezzi, ' + $r.Location + ', messaggio ' + $told) }
    foreach ($c in @(@('1', 3), @('1.5', 2), @('0', 2), @('-1', 2))) {
        $null = Set-Pieces '2'; $null = Send-Cart ('&operation=pdp-bundle&items=' + $script:id + '%2C-1%2C' + $c[0]); $q = Get-Pieces
        if ($q -ne $c[1]) { $f.Add('pacchetto [' + $c[0] + ']: ' + $q + ' invece di ' + $c[1]) }
    }
    return $f.ToArray()
}
$field = '.product-quantity input.quantity-product'
function Set-Typed([string]$sel, [string]$text) {
    $r = Invoke-KsJs $browser ('(function(){var e=' + $sel + ';if(!e)return "NO";e.scrollIntoView({block:"center"});e.focus();e.select();return "OK"})()')
    if ($r -ne 'OK') { throw ('CAMPO_NON_TROVATO ' + $sel) }
    $null = Invoke-KsCdp $browser 'Input.insertText' @{ text = $text }
}
function Get-Typed([string]$text, [string]$then) {
    Set-Typed ('document.querySelector("' + $field + '")') $text
    $null = Invoke-KsJs $browser ('(function(){var e=document.querySelector("' + $field + '");' + $then + ';return "OK"})()')
    return [string](Invoke-KsJs $browser ('document.querySelector("' + $field + '").value'))
}
# Clic vero del mouse: il campo perde il focus nello stesso gesto, come per il cliente.
function Invoke-RealClick([string]$sel) {
    $p = [string](Invoke-KsJs $browser ('(function(){var e=' + $sel + ';if(!e)return "";e.scrollIntoView({block:"center",behavior:"instant"});var r=e.getBoundingClientRect(),x=r.left+r.width/2,y=r.top+r.height/2,h=document.elementFromPoint(x,y);return (h&&(h===e||e.contains(h)))?Math.round(x)+"|"+Math.round(y):""})()'))
    if ($p -eq '') { throw ('PULSANTE_NON_CLICCABILE ' + $sel) }
    foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $browser 'Input.dispatchMouseEvent' @{ type = $t; x = [int]$p.Split('|')[0]; y = [int]$p.Split('|')[1]; button = 'left'; clickCount = 1 } }
}
# Il browser usa il carrello anonimo della prova: gli stessi cookie del file di curl.
function Copy-Cookies {
    foreach ($l in [IO.File]::ReadAllLines($jar)) {
        $p = ($l -replace '^#HttpOnly_', '').Split("`t"); if ($p.Count -lt 7 -or $p[0].StartsWith('#')) { continue }
        $null = Invoke-KsCdp $browser 'Network.setCookie' @{ name = $p[5]; value = $p[6]; url = $base + '/'; path = '/'; secure = $true; httpOnly = $true }
    }
}
function Get-BrowserFailures {
    $f = New-Object Collections.Generic.List[string]
    $page = $base + '/articolo.aspx?id=' + $script:id; $buy = 'document.querySelector("button[id$=btnAddToCart]")'
    $null = Set-Pieces '2'; Copy-Cookies; Open-KsUrl $browser $page
    foreach ($c in @(@('3', '3'), @(' 7 ', '7'), @('005', '5'), @('1,5', '1,5'), @('1.5', '1.5'), @('2,9', '2,9'), @('-4', '-4'), @('99999', '99999'))) {
        $got = Get-Typed $c[0] 'e.blur()'; if ($got -ne $c[1]) { $f.Add('uscita dal campo [' + $c[0] + ']: ' + $got + ' invece di ' + $c[1]) }
    }
    foreach ($c in @(@('1,5', 'increase', '2'), @('2,5', 'decrease', '1'), @('9999', 'increase', '9999'), @('4', 'increase', '5'))) {
        $got = Get-Typed $c[0] ('document.querySelector(".product-quantity .btn-' + $c[1] + '").click()'); if ($got -ne $c[2]) { $f.Add($c[1] + ' dopo [' + $c[0] + ']: ' + $got) }
    }
    # Acquista col mouse e Invio nel campo, partendo da 2 pezzi: con "1,5" ne restano 2 e la scheda dice perche.
    foreach ($c in @(@('1,5', 'clic', 2), @('1,5', 'invio', 2), @('4', 'clic', 4), @('3', 'invio', 3))) {
        $null = Set-Pieces '2'; Open-KsUrl $browser $page
        Set-Typed ('document.querySelector("' + $field + '")') $c[0]
        if ($c[1] -eq 'clic') { Invoke-RealClick $buy }
        else { foreach ($t in @('keyDown', 'keyUp')) { $k = @{ type = $t; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13 }; if ($t -eq 'keyDown') { $k['text'] = "`r" }; $null = Invoke-KsCdp $browser 'Input.dispatchKeyEvent' $k } }
        Wait-KsLoad $browser
        $q = Get-Pieces; $told = ([string](Invoke-KsJs $browser 'document.body.innerText')).Contains($wholeOnly)
        if ($q -ne $c[2] -or $told -ne ($c[0] -eq '1,5')) { $f.Add('scheda ' + $c[1] + ' [' + $c[0] + ']: ' + $q + ' pezzi, messaggio ' + $told) }
    }
    # Catalogo, stesso articolo con 2 pezzi nel carrello: "1,5" non aggiunge e non toglie.
    $card = '[].slice.call(document.querySelectorAll(".js-ks-cart-link[data-ks-id=\"' + $script:id + '\"]")).filter(function(b){var c=b.closest(".card-product");return c&&c.querySelector("input.ks-qty")&&b.offsetWidth>0})[0]'
    foreach ($c in @(@('1,5', 2), @('3', 3))) {
        $null = Set-Pieces '2'; Open-KsUrl $browser ($base + '/articoli.aspx?disponibile=1')
        Set-Typed ('(' + $card + ').closest(".card-product").querySelector("input.ks-qty")') $c[0]
        Invoke-RealClick ('(' + $card + ')'); Start-Sleep -Seconds 3
        $q = Get-Pieces; if ($q -ne $c[1]) { $f.Add('catalogo clic [' + $c[0] + ']: ' + $q + ' invece di ' + $c[1]) }
    }
    return $f.ToArray()
}
function Set-Site([string]$rel, [byte[]]$bytes) { [IO.File]::WriteAllBytes((Join-Path $SitePath $rel), $bytes); Start-Sleep -Seconds 2; $null = Invoke-Http '/articoli.aspx' $jar; if (-not (Open-Session)) { throw 'SESSION_NOT_OPEN' } }
# Dopo una ricompilazione la sessione puo essere nuova: gettoni riletti; l'articolo deve avere almeno 20 pezzi (15 non deve essere fermato dalla giacenza).
function Open-Session {
    $page = Invoke-Http '/articoli.aspx?disponibile=1' $jar
    $script:token = [Net.WebUtility]::HtmlDecode([regex]::Match($page.Body, 'name="csrfToken"[^>]*value="([^"]*)"').Groups[1].Value)
    $script:asyncToken = [Net.WebUtility]::HtmlDecode([regex]::Match($page.Body, 'data-ks-async-cart-token="([^"]*)"').Groups[1].Value)
    if ($script:token -eq '' -or $script:asyncToken -eq '') { return $false }
    if ($script:id -gt 0) { return $true }
    foreach ($m in [regex]::Matches($page.Body, 'value="([^"]*operation=cart-add[^"]*)"')) {
        $v = [Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
        if ($v -notmatch '(?:^|&)tcid=-1(?:&|$)' -or $v -notmatch '(?:^|&)id=(\d+)') { continue }
        $script:id = [int]$Matches[1]; $null = Set-Pieces '20'; if ((Get-Pieces) -eq 20) { return $true }
        $script:id = 0
    }
    return $false
}
$script:id = 0
try {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $repo[$f]) }
    Start-Sleep -Seconds 2
    if (-not (Open-Session)) { throw 'NO_ARTICLE_WITH_20_PIECES' }
    $s = @(Get-ServerFailures); foreach ($x in $s) { Write-Host ('       ' + $x) }
    Check ($s.Count -eq 0) 'S01 server: solo numeri interi, carrello invariato e messaggio chiaro negli altri casi'
    if (-not $SkipBrowser) {
        . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
        $browser = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
        $w = @(Get-BrowserFailures); foreach ($x in $w) { Write-Host ('       ' + $x) }
        Check ($w.Count -eq 0) 'B01 browser: nella scheda prodotto la virgola non moltiplica mai la quantita'
    }
    if (-not $SkipMutants) {
        $oldRead = 'Dim old As Decimal = 0D : Decimal.TryParse(quantityRaw, NumberStyles.Any, CultureInfo.InvariantCulture, old) : requestedQuantity = CInt(old)' + "`r`n            If requestedQuantity <= 0 Then"
        $mutants = @(
            @{ N = 'M1 lettura di prima nella quantita impostata'; F = 'cart_add.aspx.vb'; O = 'If Not CartQuantityRule.TryParseLineText(quantityRaw, requestedQuantity) Then'; W = $oldRead; Where = 'S'; Red = '^imposta \[1,5\]' },
            @{ N = 'M2 decimali letti nel catalogo'; F = 'App_Code/CartQuantityRule.vb'; O = 'NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, quantity)'; W = 'NumberStyles.Any, CultureInfo.InvariantCulture, quantity)'; O2 = '"^-?[0-9]{1,4}$"'; W2 = '"^.{1,6}$"'; Where = 'S'; Red = '^catalogo \[1,5\]' },
            @{ N = 'M3 messaggio non riconosciuto dalla scheda'; F = 'articolo.aspx.vb'; O = '"invalid-quantity"'; W = '"altro"'; Where = 'S'; Red = '^messaggio per' },
            @{ N = 'M4 virgola tolta da keepstore-product'; F = ($js + 'keepstore-product.js'); O = 'return /^[0-9]{1,4}$/.test(text) ? parseInt(text, 10) : 0;'; W = "return parseInt(text.replace(/\D/g, ''), 10) || 0;"; Where = 'B'; Red = '^scheda clic \[1,5\]: 15' },
            @{ N = 'M5 troncamento in product-ui'; F = ($js + 'product-ui.js'); O = 'if (/^[0-9]{1,4}$/.test(text) && toInt(text, 0) > 0) '; W = ''; Where = 'B'; Red = '^scheda clic \[1,5\]: 1 ' }
        )
        foreach ($m in $mutants) {
            if ($m.Where -eq 'B' -and $SkipBrowser) { continue }
            $src = $utf8.GetString($repo[$m.F]); $bad = $src.Replace($m.O, $m.W); if ($m.ContainsKey('O2')) { $bad = $bad.Replace($m.O2, $m.W2) }
            if ($bad -eq $src) { throw ('MUTANTE_NON_APPLICATO ' + $m.N) }
            Set-Site $m.F $utf8.GetBytes($bad)
            if ($m.Where -eq 'B') { $null = Invoke-KsCdp $browser 'Network.clearBrowserCache' @{}; $w = @(Get-BrowserFailures) } else { $w = @(Get-ServerFailures) }
            Check (@($w | Where-Object { $_ -match $m.Red }).Count -gt 0) ($m.N + ': fermato (' + $w.Count + ')')
            Set-Site $m.F $repo[$m.F]
        }
    }
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione') }
finally {
    if ($null -ne $browser) { Stop-KsBrowser $browser }
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $original[$f]) }
    if ($script:id -gt 0) { Start-Sleep -Seconds 2; try { $null = Open-Session; $null = Send-Cart '&operation=cart-clear'; Check ((Get-Pieces) -eq 0) 'Z01 carrello di prova svuotato' } catch { Write-Host '  FAIL carrello di prova'; $e2e.Add('carrello') } }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($e2e.Count -gt 0) { Write-Host ('CART_QUANTITY_COMMA FAIL: ' + $e2e.Count); exit 1 }
Write-Host 'CART_QUANTITY_COMMA PASS'
exit 0
