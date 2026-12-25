[CmdletBinding()]
param([switch]$Mutants, [switch]$PlaceLabOrder, [string]$MutantFilter = '', [string]$Only = 'ABCDE', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CHECKOUT-CONFIRM-GET-STATE-1A. Ritorni nel checkout aperti con un link (pricechanged, addresserror, noteerror, checkoutfailed):
# la conferma non si apre mai senza vettore e pagamento, le scelte del cliente restano, e dopo il ritorno l'ordine si puo rivedere
# e inviare (il parametro nell'indirizzo vale solo all'apertura della pagina, non a ogni clic successivo).
# Prova sul sito LAB (https, 127.0.0.1, porta 18843, database di prova) con l'utente PROVA. Il prezzo cambia davvero: la prova alza di 1 euro
# il prezzo (offerta o listino) dell'articolo nel carrello di PROVA sul LAB e lo rimette com'era alla fine; per E usa una sede temporanea. Solo con -PlaceLabOrder invia UN ordine di prova sul LAB.
# Mutazioni (-Mutants) sulla copia LAB, file rimessi. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$files = @('carrello.aspx.vb')
$fail = 0; $checks = 0
function Assert-Step([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }
function Read-Bytes([string]$p) { if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllBytes($p) }; return $null }
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = Read-Bytes (Join-Path $root $f) }
$siteBytes = @{}; foreach ($f in $files) { $siteBytes[$f] = Read-Bytes (Join-Path $SitePath $f) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$base = 'https://www.taikun.it:18843'
function Write-Site([string]$rel, $bytes) {
    $p = Join-Path $SitePath $rel; $now = Read-Bytes $p
    if ($null -eq $now -or [Convert]::ToBase64String($now) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
$helpers = @'
(function(){
window.__pick=function(kind,re){var sel='input[type=radio][id*='+(kind==='v'?'rbSpedizione':'rbPagamento')+']';var rx=new RegExp(re);return [].filter.call(document.querySelectorAll(sel),function(e){var c=e.closest('tr')||e.parentNode;return e.getClientRects().length&&!e.disabled&&rx.test(c.textContent);})[0]||null;};
window.__st=function(){var t=function(i){var e=document.getElementById(i);return e&&e.getClientRects().length?e.textContent.replace(/\s+/g,' ').trim():'';};
 var s=document.querySelector('section.ks-cart-page');var sel=function(k){var e=[].filter.call(document.querySelectorAll('input[type=radio][id*='+k+']'),function(x){return x.checked&&x.getClientRects().length;})[0];return e?(e.getAttribute('aria-label')||'?'):'';};
 return JSON.stringify({step:s?((s.className.match(/ks-cart-step-(\w+)/)||['',''])[1]):'',ship:sel('rbSpedizione'),pay:sel('rbPagamento'),note:(document.getElementById('MainContent_txtNoteSpedizione')||{}).value||'',ins:!!(document.getElementById('MainContent_cbAssicurazione')||{}).checked,cnote:t('MainContent_lblConfirmNotes'),caddr:t('MainContent_lblConfirmShippingAddress'),baddr:t('MainContent_lblConfirmBillingAddress'),focus:(document.activeElement||{}).id||'',cship:t('MainContent_lblConfirmShippingMethod'),cpay:t('MainContent_lblConfirmPaymentMethod'),ctot:t('MainContent_lblConfirmTotal'),send:!!document.getElementById('MainContent_btInviaOrdine'),price:t('MainContent_pnlCartPriceRevalidation'),err:t('pnlCheckoutSubmitError'),addr:t('MainContent_lblAddressSelectionMessage'),q:location.search,title:location.pathname+' '+document.title.slice(0,60),body:document.body.innerText.length});};
return 1;})()
'@
function Wait-Ready($b) { for ($i = 0; $i -lt 150; $i++) { try { if ((Js $b "document.readyState==='complete'") -eq 'true') { break } } catch { }; Start-Sleep -Milliseconds 200 }; Start-Sleep -Milliseconds 300; $null = Invoke-KsJs $b $helpers }
function Open-Page($b, [string]$path) { Open-KsUrl $b ($base + $path) 300 | Out-Null; Wait-Ready $b }
function State($b) { return (Js $b 'window.__st()') | ConvertFrom-Json }
function Show($s) { return ('passo=' + $s.step + ' vettore="' + $s.ship + '" pagamento="' + $s.pay + '" conferma="' + $s.cship + ' / ' + $s.cpay + ' / ' + $s.ctot + '" avviso="' + ($s.price + $s.err + $s.addr) + '" ' + $s.q + $(if (-not $s.step) { ' PAGINA ' + $s.title + ' ' + $s.body })) }
function Act($b, [string]$expr) { $null = Invoke-KsJs $b 'window.__old=1;1'; $null = Invoke-KsJs $b $expr; for ($i = 0; $i -lt 60; $i++) { Start-Sleep -Milliseconds 250; try { if ((Js $b 'String(window.__old)') -ne '1') { break } } catch { } }; Wait-Ready $b }
function Pick($b, [string]$k, [string]$re) { if ((Js $b ("var __e=window.__pick('" + $k + "','" + $re + "');!__e?'none':(__e.checked?'done':'go')")) -eq 'go') { Act $b ("window.__pick('" + $k + "','" + $re + "').click();1") } }
function To-Confirm($b) { if ((Js $b "!!document.getElementById('MainContent_btnVaiConfermaOrdine')") -eq 'true') { Act $b "document.getElementById('MainContent_btnVaiConfermaOrdine').click();1" } }
# invio senza accettare le condizioni: il server risponde con un errore certo e nessun ordine parte
function Send-NoTerms($b) { Act $b "window.ksValidateCheckoutTermsConsent=function(){return true};document.getElementById('MainContent_btInviaOrdine').click();1" }
# invio vero: nella parte B col prezzo appena alterato (il sito si ferma prima dell'ordine) oppure con -PlaceLabOrder
function Send-Order($b) { Act $b "(function(){var c=document.getElementById('chkTermsConsent');if(c&&!c.checked)c.click();document.getElementById('MainContent_btInviaOrdine').click();return 1})()" }
function Enter-Step2($b) {
    for ($try = 0; $try -lt 3; $try++) {
        Open-Page $b '/carrello.aspx'
        if ((Js $b "!!document.getElementById('MainContent_btCompleta')") -eq 'true') { Act $b "document.getElementById('MainContent_btCompleta').click();1" }
        if ((State $b).step -eq 'checkout') { return $true }
        Open-Page $b '/login.aspx'
        if ((Js $b '!!document.querySelector("#MainContent_tbPassword")') -eq 'true') { Set-KsValue $b '#MainContent_tbUsername' $testUser; Set-KsValue $b '#MainContent_tbPassword' (Get-Secret); Invoke-KsClick $b '#MainContent_btnLogin'; Start-Sleep -Seconds 3 }
        Open-Page $b '/carrello.aspx'
        if ((Js $b "document.querySelectorAll('tr.tf-cart-item').length") -eq '0') {
            Open-Page $b '/articoli.aspx?q=mouse'
            $null = Invoke-KsJs $b "(function(){var x=[].filter.call(document.querySelectorAll('button.js-ks-cart-link'),function(e){return e.offsetParent!==null})[0];if(x){x.click()};return 1})()"; Start-Sleep -Seconds 3
        }
    }
    return $false
}
$ship = 'Liccardi'; $pay = 'Bonifico'
function Confirmed($s) { return ($s.step -eq 'confirm' -and $s.cship -match $ship -and $s.cpay -match $pay -and $s.send) }
function Kept($s) { return ($s.step -eq 'checkout' -and $s.ship -match $ship -and $s.pay -match $pay) }
$script:who = $null; $script:priceSaved = $null; $script:seat = 0; $script:seatUndo = ''; $script:step = 0
function Get-Who {
    if ($null -ne $script:who) { return $script:who }
    $v = (Get-Scalar ("SELECT CONCAT_WS('|', id, UtentiId, Listino) AS ksval FROM vlogin WHERE AziendeId=1 AND UserName='" + $testUser + "' LIMIT 1;")).Split('|')
    $script:who = @{ Login = [int]$v[0]; User = [int]$v[1]; List = [int]$v[2] }; return $script:who
}
function Write-Lab([string]$sql) { $o = Invoke-Sql $sql -Write; if ($LASTEXITCODE -ne 0) { throw ('SQL_LAB ' + ($o -join ' ')) } }
# prezzo +1, +2...: offerta applicata alla riga del carrello oppure listino; i valori di partenza si rimettono identici
function Raise-Price {
    $w = Get-Who
    if ($null -eq $script:priceSaved) {
        $q = "SELECT GROUP_CONCAT(x.v SEPARATOR '|') AS ksval FROM (SELECT DISTINCT CONCAT_WS(':', 'o', o.id, o.Prezzo, 0) AS v FROM offerte o JOIN offertedettaglio d ON d.OfferteId=o.id JOIN carrello c ON c.OfferteDettaglioId=d.id WHERE c.LoginId=$($w.Login) AND o.Prezzo>0 UNION SELECT DISTINCT CONCAT_WS(':', 'l', l.id, l.Prezzo, l.PrezzoIvato) FROM articoli_listini l JOIN carrello c ON c.ArticoliId=l.ArticoliId WHERE c.LoginId=$($w.Login) AND l.NListino=$($w.List) AND COALESCE(c.OfferteDettaglioId,0)=0) x;"
        $saved = @((Get-Scalar $q).Split('|') | Where-Object { $_ -match '^[ol]:\d+:[\d.]+:[\d.]+$' })
        if ($saved.Count -eq 0) { throw 'PREZZO_NON_TROVATO' }
        $script:priceSaved = $saved
    }
    $script:step++; Write-Lab (Price-Sql $script:step)
}
function Price-Sql([int]$add) {
    $sql = ''
    foreach ($x in $script:priceSaved) {
        $p = $x.Split(':')
        if ($p[0] -eq 'o') { $sql += "UPDATE offerte SET Prezzo=$($p[2])+$add WHERE id=$($p[1]);" }
        else { $sql += "UPDATE articoli_listini SET Prezzo=$($p[2])+$add, PrezzoIvato=$($p[3])+1.22*$add WHERE id=$($p[1]);" }
    }
    return $sql
}
# sede alternativa predefinita temporanea; le predefinite di partenza si rimettono in Restore-Lab
function Add-Seat {
    if ($script:seat) { return }
    $u = (Get-Who).User
    $old = Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id), '0') AS ksval FROM utentiindirizzi WHERE UtenteId=$u AND Predefinito=1 AND COALESCE(RagioneSocialeA,'')<>'KSPROVA SEDE';"
    $script:seatUndo = "UPDATE utentiindirizzi SET Predefinito=1 WHERE UtenteId=$u AND id IN ($old);"; $script:seat = 1
    Write-Lab "DELETE FROM utentiindirizzi WHERE UtenteId=$u AND RagioneSocialeA='KSPROVA SEDE'; UPDATE utentiindirizzi SET Predefinito=0 WHERE UtenteId=$u; INSERT INTO utentiindirizzi (UtenteId, RagioneSocialeA, NomeA, IndirizzoA, CapA, CittaA, ProvinciaA, Zona, TelefonoA, CellulareA, FaxA, Note, NazioneA, Predefinito) VALUES ($u, 'KSPROVA SEDE', 'KSPROVA', 'VIA KSPROVA 1', '80100', 'NAPOLI', 'NA', '', '0810000000', '', '', '', 'IT', 1);"
}
function Restore-Lab {
    if ($null -ne $script:priceSaved) { Write-Lab (Price-Sql 0); $script:priceSaved = $null; $script:step = 0 }
    if ($script:seat) { Write-Lab ("DELETE FROM utentiindirizzi WHERE UtenteId=" + (Get-Who).User + " AND RagioneSocialeA='KSPROVA SEDE';" + $script:seatUndo); $script:seat = 0 }
}
function To-Base($b) { if (-not (Enter-Step2 $b)) { throw 'passo spedizione e pagamento non raggiunto' }; Pick $b 'v' $ship; Pick $b 'p' $pay; To-Confirm $b }
function Invoke-Scenario([string]$parts) {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        # A il prezzo cambia mentre il cliente e al carrello: resta al carrello con l'avviso e poi va avanti
        if ($parts.Contains('A')) {
            $null = Enter-Step2 $b; Open-Page $b '/carrello.aspx'; Raise-Price
            Act $b "document.getElementById('MainContent_btCompleta').click();1"
            $s = State $b; Assert-Step 'A1' ($s.q -eq '?pricechanged=1' -and $s.step -eq 'cart' -and $s.price -ne '') ('prezzo cambiato dal carrello -> resta al carrello con l''avviso: ' + (Show $s))
            Act $b "(document.getElementById('MainContent_btCompleta')||document.body).click();1"
            $s = State $b; Assert-Step 'A2' ($s.step -eq 'checkout' -and $s.ship -ne '') ('da li si va avanti: ' + (Show $s))
        }
        # B il prezzo cambia sulla conferma, all'invio
        if ($parts.Contains('B')) {
            if (-not (Enter-Step2 $b)) { throw 'passo 2 non raggiunto' }; Pick $b 'v' $ship; Pick $b 'p' $pay
            $insOn = (Js $b "(function(){var e=document.getElementById('MainContent_cbAssicurazione');return !!e&&!e.disabled&&e.getClientRects().length>0})()") -eq 'true'
            if ($insOn -and -not (State $b).ins) { Act $b "document.getElementById('MainContent_cbAssicurazione').click();1" }
            $null = Invoke-KsJs $b "document.getElementById('MainContent_txtNoteSpedizione').value='nota di prova ks';1"
            To-Confirm $b; $c1 = State $b; Assert-Step 'B1' ((Confirmed $c1) -and $c1.cnote -match 'nota di prova ks') ('conferma normale: ' + (Show $c1))
            Raise-Price; Send-Order $b
            $s = State $b; Assert-Step 'B2' ((Kept $s) -and $s.q -eq '?pricechanged=1' -and $s.price -ne '' -and $s.err -eq '') ('prezzo cambiato all''invio: solo l''avviso del prezzo e scelte presenti: ' + (Show $s))
            Assert-Step 'B2n' ($s.note -eq 'nota di prova ks' -and $s.ins -eq $insOn) ('note e assicurazione restano: "' + $s.note + '" assicurazione=' + $s.ins + ' (attesa ' + $insOn + ')')
            To-Confirm $b; $s = State $b; Assert-Step 'B3' ((Confirmed $s) -and $s.ctot -ne $c1.ctot -and $s.cnote -match 'nota di prova ks') ('da li la conferma e completa col totale nuovo (' + $c1.ctot + ' -> ' + $s.ctot + '): ' + (Show $s))
            if ($script:PlaceNow) {
                $script:PlaceNow = $false
                Send-Order $b; Start-Sleep -Seconds 5; Wait-Ready $b
                $t = (Js $b 'document.body.innerText') -replace '\s+', ' '
                Assert-Step 'B4' ($t -match 'Ordine inviato' -and $t -match '(?i)bonifico') ('ordine di prova sul LAB dopo il ritorno: ' + [regex]::Match($t, 'Ordine N\. ([0-9]+)').Value)
            }
        }
        # C ritorno da un errore dell'invio e link pricechanged aperto a mano
        if ($parts.Contains('C')) {
            To-Base $b; Send-NoTerms $b; $s = State $b
            Assert-Step 'C1' ($s.q -match 'checkoutfailed=1' -and $s.err -match 'Condizioni' -and $s.err -match 'Rivedi ordine' -and $s.focus -eq 'pnlCheckoutSubmitError' -and (Kept $s)) ('errore dell''invio: messaggio e scelte presenti: ' + (Show $s))
            To-Base $b; Open-Page $b '/carrello.aspx?pricechanged=1'; $s = State $b
            Assert-Step 'C2' (Kept $s) ('link pricechanged dalla conferma: scelte presenti: ' + (Show $s))
            Pick $b 'p' 'Contanti|Carta|PayPal'; $s = State $b
            Assert-Step 'C3' ($s.step -eq 'checkout' -and $s.pay -ne '' -and $s.pay -notmatch $pay) ('si puo cambiare pagamento: ' + (Show $s))
        }
        # D dopo addresserror e noteerror si arriva davvero all'invio
        if ($parts.Contains('D')) {
            foreach ($q in @('addresserror', 'noteerror')) {
                $null = Enter-Step2 $b; Open-Page $b ('/carrello.aspx?' + $q + '=1'); Pick $b 'v' $ship; Pick $b 'p' $pay; To-Confirm $b; $s = State $b
                $ok = Confirmed $s; $a = Show $s; if ($s.send) { Send-NoTerms $b }; $s = State $b
                Assert-Step ('D-' + $q) ($ok -and $s.err -match 'Condizioni') ('dopo ' + $q + ' l''invio arriva al controllo delle condizioni: ' + $a + ' => ' + (Show $s))
            }
        }
        # E l'indirizzo principale scelto dal cliente vale anche se esiste una sede predefinita
        if ($parts.Contains('E')) {
            Add-Seat; $null = Enter-Step2 $b
            Act $b "(function(){var e=document.getElementById('MainContent_LstScegliIndirizzo');e.value='0';e.dispatchEvent(new Event('change',{bubbles:true}));return 1})()"
            Pick $b 'v' $ship; Pick $b 'p' $pay; To-Confirm $b; $s = State $b
            Assert-Step 'E1' ((Confirmed $s) -and $s.caddr -notmatch 'KSPROVA' -and $s.caddr -ne '') ('conferma con l''indirizzo principale: ' + ($s.caddr -match 'KSPROVA'))
            Send-NoTerms $b; To-Confirm $b; $s = State $b
            Assert-Step 'E2' ((Confirmed $s) -and $s.caddr -notmatch 'KSPROVA' -and $s.caddr -ne '') ('anche dopo un errore dell''invio: ' + ($s.caddr -match 'KSPROVA'))
        }
    } catch { Assert-Step 'X00' $false ('errore dello scenario: ' + $_.Exception.Message) } finally { Stop-KsBrowser $b }
}

$nl = "`r`n"
$mutantTable = [ordered]@{
    'MU1' = @{ Part = 'C'; Expect = 'C1'; Old = "invio fermo).$nl                SetCheckoutStep(""checkout"")"; New = "invio fermo).$nl                SetCheckoutStep(""confirm"")" }
    'MU2' = @{ Part = 'B'; Expect = 'B2n'; Old = "Then$nl            RestoreCheckoutDraftSelectionAfterPrg()"; New = "Then$nl" }
    'MU3' = @{ Part = 'D'; Expect = 'D-addresserror'; Old = '("addresserror"), "1", StringComparison.OrdinalIgnoreCase) AndAlso Not Page.IsPostBack Then'; New = '("addresserror"), "1", StringComparison.OrdinalIgnoreCase) Then' }
    'MU4' = @{ Part = 'B'; Expect = 'B2'; Old = 'CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.PriceChanged)'; New = 'SafeRedirectLocal("/carrello.aspx?pricechanged=1")' }
    'MU5' = @{ Part = 'E'; Expect = 'E1'; Old = "SetCartShippingAddressIsManual(True) ' anche 0 = indirizzo principale: vale"; New = "SetCartShippingAddressIsManual(authoritativeDraft.ShippingAddressId > 0) ' vale" }
    'MU7' = @{ Part = 'E'; Expect = 'E2'; Old = "SetCartShippingAddressIsManual(True) ' anche 0 = indirizzo principale$nl"; New = "SetCartShippingAddressIsManual(draft.ShippingAddressId > 0)$nl" }
    'MU6' = @{ Part = 'A'; Expect = 'A1'; Old = "SetCheckoutStep(""cart"")$nl            SafeRedirectLocal(""/carrello.aspx?pricechanged=1"")"; New = "SetCheckoutStep(""cart"")$nl            SafeRedirectLocal(""carrello.aspx?pricechanged=1"")" }
}
try {
    foreach ($f in $files) { Write-Site $f $repoBytes[$f] }
    $script:PlaceNow = [bool]$PlaceLabOrder
    Invoke-Scenario $Only; Restore-Lab
    if ($Mutants) {
        foreach ($k in $mutantTable.Keys) {
            if ($MutantFilter -and $k -notlike $MutantFilter) { continue }
            $mu = $mutantTable[$k]; $raw = $repoBytes['carrello.aspx.vb']
            $text = $utf8.GetString($raw); $count = ([regex]::Matches($text, [regex]::Escape($mu.Old))).Count
            if ($count -ne 1) { Assert-Step $k $false ('mutazione non applicabile (' + $count + ')'); continue }
            Write-Site 'carrello.aspx.vb' $utf8.GetBytes($text.Replace($mu.Old, $mu.New))
            $sf = $script:fail; $sc = $script:checks
            $out = & { Invoke-Scenario $mu.Part } 6>&1 | Out-String
            $killed = $out -match ('FAIL ' + $mu.Expect + ' '); $script:fail = $sf; $script:checks = $sc
            Assert-Step $k $killed ('mutazione presa da ' + $mu.Expect)
            if (-not $killed) { Write-Host $out }; Restore-Lab
        }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); $fail++ } finally { try { Restore-Lab } catch { Write-Host ('FAIL RIPRISTINO ' + $_.Exception.Message); $fail++ }; foreach ($f in $files) { Write-Site $f $siteBytes[$f] } }
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CHECKOUT_RETURN_STATE_FAIL'; exit 1 }
Write-Host 'CHECKOUT_RETURN_STATE_PASS'
