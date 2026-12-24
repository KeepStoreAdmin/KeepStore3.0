[CmdletBinding()]
param([switch]$Mutants, [switch]$SourceOnly, [switch]$PlaceLabOrder, [string]$MutantFilter = '', [int]$Rounds = 3, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CHECKOUT-STEPS-1A. Passo "Spedizione e pagamento" del carrello: sezioni nell'ordine Dove consegniamo, Consegna, Pagamento;
# nessun pagamento preselezionato (ne dal dato Predefinito ne dalla prima riga), messaggio nella sezione Pagamento se manca;
# dopo ogni scelta (vettore, pagamento) la pagina torna con il controllo scelto allo stesso posto e col fuoco; la conferma
# mostra il pagamento scelto. Prova sul sito LAB (https, 127.0.0.1, porta 18843, database di prova) con l'utente di prova
# PROVA; arriva fino alla conferma. Solo con -PlaceLabOrder invia UN ordine di prova sul LAB con Bonifico (non la prima riga
# dei pagamenti): l'e-mail non parte (credenziale SMTP assente sul PC). Mutazioni (-Mutants) sulla copia LAB, file rimessi.
# Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$js = 'Public\assets\keepstore\js\ks-checkout-place.js'
$files = @('carrello.aspx', 'carrello.aspx.vb', $js)
$fail = 0; $checks = 0
function Assert-Step([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p) }

# ---------------- sorgente ----------------
$aspx = Read-Repo 'carrello.aspx'; $vb = Read-Repo 'carrello.aspx.vb'; $jsText = Read-Repo $js
Assert-Step 'S01' ($aspx -notmatch "checked='<%#: Eval\(""Predefinito""\) %>'") 'il pagamento non si preseleziona dal dato Predefinito'
Assert-Step 'S02' ($vb -notmatch 'firstSelectableIndex') 'nessuna scelta automatica della prima riga di pagamento'
Assert-Step 'S03' ($aspx -match 'js/ks-checkout-place\.js' -and $jsText -match 'scrollBehavior' -and $jsText -match 'sessionStorage') 'script che rimette il controllo scelto al suo posto'
Assert-Step 'S04' ($aspx.IndexOf('ID="PnlSpedizione"') -gt 0 -and $aspx.IndexOf('ID="PnlSpedizione"') -lt $aspx.IndexOf('<div id="promo_vettori">')) 'indirizzo di consegna prima della scelta del vettore nel markup'
if ($SourceOnly) { Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail); if ($fail) { Write-Host 'CHECKOUT_STEPS_FAIL'; exit 1 }; Write-Host 'CHECKOUT_STEPS_PASS'; exit 0 }

# ---------------- sito LAB ----------------
function Read-Bytes([string]$p) { if (Test-Path -LiteralPath $p) { return [IO.File]::ReadAllBytes($p) }; return $null }
$repoBytes = @{}; foreach ($f in $files) { $repoBytes[$f] = Read-Bytes (Join-Path $root $f) }
$siteBytes = @{}; foreach ($f in $files) { $siteBytes[$f] = Read-Bytes (Join-Path $SitePath $f) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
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
window.__kf=function(kind,re){var sel=kind==='v'?'input[type=radio][id*=rbSpedizione]':'input[type=radio][id*=rbPagamento]';var rx=new RegExp(re);return [].filter.call(document.querySelectorAll(sel),function(e){var c=e.closest('tr')||e.parentNode;return e.getClientRects().length&&rx.test(c.textContent);})[0]||null;};
window.__kc={
 order:function(){var ids=['MainContent_PnlSpedizione','MainContent_pSpedizione','MainContent_pPagamento','CheckoutCouponSlot','MainContent_Panel_Note'];return ids.map(function(i){var e=document.getElementById(i);return e&&e.getClientRects().length?Math.round(e.getBoundingClientRect().top+scrollY):-1;}).join(',');},
 payChecked:function(){return [].filter.call(document.querySelectorAll('input[type=radio][id*=rbPagamento]'),function(e){return e.checked;}).length;},
 payId:function(){var e=document.querySelector('[id$=tbPagamenti]');return e?e.value:'(none)';},
 payMsg:function(){var e=document.getElementById('MainContent_lblPaymentSelectionMessage');if(!e||!e.textContent.trim())return '';var r=e.getBoundingClientRect();return JSON.stringify({text:e.textContent.trim(),role:e.getAttribute('role'),inPay:!!e.closest('#MainContent_pPagamento'),top:Math.round(r.top),vh:innerHeight});},
 step:function(){var s=document.querySelector('section.ks-cart-page');return s?(s.className.match(/ks-cart-step-\w+/)||[''])[0]:'';},
 confirmPay:function(){var p=document.getElementById('MainContent_lblConfirmPaymentMethod');return p?p.textContent.trim():'(none)';}
};return 1;})()
'@
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
function Wait-Ready($b) { for ($i = 0; $i -lt 150; $i++) { try { if ((Js $b "document.readyState==='complete'") -eq 'true') { break } } catch { }; Start-Sleep -Milliseconds 200 }; Start-Sleep -Milliseconds 300; $null = Invoke-KsJs $b $helpers }
function Open-Page($b, [string]$path) { Open-KsUrl $b ($base + $path) 300 | Out-Null; Wait-Ready $b }
function Enter-Step2($b) {
    for ($try = 0; $try -lt 2; $try++) {
        Open-Page $b '/carrello.aspx'
        if ((Js $b "!!document.getElementById('MainContent_btCompleta')") -eq 'true') { Invoke-KsClick $b '#MainContent_btCompleta'; Start-Sleep -Seconds 3; Wait-Ready $b }
        if ((Js $b "!!document.getElementById('MainContent_pPagamento')") -eq 'true') { return $true }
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
# sceglie un'opzione portata a 368 px circa dall'alto, senza animazione; ritorna la distanza dall'alto dopo la ricarica e il fuoco
function Pick($b, [string]$kind, [string]$re) {
    $null = Invoke-KsJs $b $helpers
    $ok = Js $b ("(function(){document.documentElement.style.scrollBehavior='auto';var r=window.__kf('" + $kind + "','" + $re + "');if(!r||r.disabled)return 'none';r.scrollIntoView({block:'center',behavior:'instant'});return 'ok'})()")
    if ($ok -ne 'ok') { return $null }
    Start-Sleep -Milliseconds 500
    $before = [int](Js $b ("Math.round(window.__kf('" + $kind + "','" + $re + "').getBoundingClientRect().top)"))
    $null = Invoke-KsJs $b ("(function(){window.__kf('" + $kind + "','" + $re + "').click();return 1})()")
    Start-Sleep -Seconds 3
    Wait-Ready $b
    Start-Sleep -Milliseconds 900
    $after = [int](Js $b ("Math.round(window.__kf('" + $kind + "','" + $re + "').getBoundingClientRect().top)"))
    $focus = Js $b ("document.activeElement===window.__kf('" + $kind + "','" + $re + "')")
    $checked = Js $b ("window.__kf('" + $kind + "','" + $re + "').checked")
    return [pscustomobject]@{ Before = $before; After = $after; Focus = ($focus -eq 'true'); Checked = ($checked -eq 'true') }
}

function Invoke-Scenario {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        if (-not (Enter-Step2 $b)) { Assert-Step 'C00' $false 'passo spedizione e pagamento raggiunto'; return }
        # T1 ordine delle sezioni
        $o = @((Js $b 'window.__kc.order()').Split(',') | ForEach-Object { [int]$_ })
        Assert-Step 'T1' ($o[0] -ge 0 -and $o[0] -lt $o[1] -and $o[1] -lt $o[2] -and $o[2] -lt $o[3] -and ($o[4] -lt 0 -or $o[3] -lt $o[4])) ('sezioni: indirizzo, consegna, pagamento, sconto, note (' + ($o -join ',') + ')')
        # T2 nessun pagamento preselezionato
        Assert-Step 'T2' ((Js $b 'window.__kc.payChecked()') -eq '0' -and (Js $b 'window.__kc.payId()') -eq '') ('nessun pagamento spuntato ne registrato all''apertura (spuntati ' + (Js $b 'window.__kc.payChecked()') + ', id "' + (Js $b 'window.__kc.payId()') + '")')
        # T3 Rivedi ordine senza pagamento
        $null = Invoke-KsJs $b "document.getElementById('MainContent_btnVaiConfermaOrdine').click();1"; Start-Sleep -Seconds 3; Wait-Ready $b; Start-Sleep -Milliseconds 600
        $m = Js $b 'window.__kc.payMsg()'
        $ok3 = $false
        if ($m) { $mo = $m | ConvertFrom-Json; $ok3 = ($mo.role -eq 'alert' -and $mo.inPay -and $mo.top -ge 0 -and $mo.top -lt $mo.vh -and (Js $b 'window.__kc.step()') -eq 'ks-cart-step-checkout') }
        Assert-Step 'T3' $ok3 ('senza pagamento resta nel passo, messaggio nella sezione Pagamento in vista: ' + $m)
        # T4 scelta: controllo allo stesso posto e col fuoco (si torna al passo 2 se il passo precedente e andato oltre)
        if ((Js $b 'window.__kc.step()') -ne 'ks-cart-step-checkout') { $null = Enter-Step2 $b }
        $bad = @(); $n = 0
        for ($r = 0; $r -lt $Rounds; $r++) {
            foreach ($pair in @(@('v', 'Liccardi'), @('p', 'Bonifico'), @('v', 'Ritiro'), @('v', 'SDA'), @('p', 'Contanti'))) {
                $res = Pick $b $pair[0] $pair[1]
                if ($null -eq $res) { continue }
                $n++
                if ([Math]::Abs($res.After - $res.Before) -gt 40 -or -not $res.Focus -or -not $res.Checked) { $bad += ($pair[1] + ':' + $res.Before + '->' + $res.After + ' fuoco=' + $res.Focus + ' scelto=' + $res.Checked) }
            }
        }
        Assert-Step 'T4' ($n -ge 6 -and $bad.Count -eq 0) ('dopo ogni scelta il controllo resta al suo posto e col fuoco (' + ($n - $bad.Count) + ' su ' + $n + ') ' + ($bad -join '; '))
        # T5 scelta esplicita conservata dopo un cambio di vettore compatibile
        $null = Pick $b 'p' 'Bonifico'
        $null = Pick $b 'v' 'Liccardi'
        Assert-Step 'T5' ((Js $b "!!(window.__kf('p','Bonifico')||{}).checked") -eq 'true' -and (Js $b 'window.__kc.payId()') -ne '') 'il pagamento scelto resta dopo un cambio di vettore'
        # T6 conferma con il pagamento scelto
        $null = Invoke-KsJs $b "document.getElementById('MainContent_btnVaiConfermaOrdine').click();1"; Start-Sleep -Seconds 4; Wait-Ready $b
        $post = Js $b 'window.__kc.confirmPay()'
        Assert-Step 'T6' ($post -match 'Bonifico') ('la conferma mostra il pagamento scelto: "' + $post + '"')
        if ($script:PlaceLabOrderNow) {
            # T7 invio dalla conferma: i radio di pagamento sono nascosti e non arrivano dal browser
            $null = Invoke-KsJs $b '(function(){var c=document.getElementById("chkTermsConsent");if(c&&!c.checked){c.click();}return 1})()'
            $null = Invoke-KsJs $b "document.getElementById('MainContent_btInviaOrdine').click();1"; Start-Sleep -Seconds 8; Wait-Ready $b
            $t = (Js $b 'document.body.innerText') -replace '\s+', ' '
            $num = [regex]::Match($t, 'Ordine N\. ([0-9]+)')
            $pay = [regex]::Match($t, '(?i)(bonifico[^.]{0,30}|carta di credito|contanti)')
            Assert-Step 'T7' ($t -match 'Ordine inviato' -and $num.Success -and $pay.Success -and $pay.Value -match '(?i)bonifico') ('ordine di prova sul LAB inviato con Bonifico: n. ' + $num.Groups[1].Value + ', pagamento "' + $pay.Value + '"')
            $script:PlaceLabOrderNow = $false
        }
        # torna al passo 2 senza inviare nulla
        Open-Page $b '/carrello.aspx'
    } catch { Assert-Step 'X00' $false ('errore dello scenario: ' + $_.Exception.Message) } finally { Stop-KsBrowser $b }
}

$mutantTable = [ordered]@{
    'MU1' = @{ File = 'carrello.aspx'; Old = "id=""rbPagamento"" runat=""server"" checked='false'"; New = "id=""rbPagamento"" runat=""server"" checked='<%#: Eval(""Predefinito"") %>'"; Expect = 'T2' }
    'MU2' = @{ File = 'carrello.aspx.vb'; Old = "    If sel = False Then`r`n        ' CHECKOUT-STEPS-1A"; New = "    If sel = False AndAlso gvPagamento.Rows.Count > 0 Then`r`n        rb = TryCast(gvPagamento.Rows(0).FindControl(""rbPagamento""), Control)`r`n        If rb IsNot Nothing Then RbSetChecked(rb, True)`r`n        Dim ksMu As Label = TryCast(gvPagamento.Rows(0).FindControl(""lblId""), Label)`r`n        If ksMu IsNot Nothing Then Me.tbPagamenti.Text = ksMu.Text`r`n    ElseIf False Then`r`n        ' CHECKOUT-STEPS-1A"; Expect = 'T2' }
    'MU3' = @{ File = $js; Old = "root.style.scrollBehavior = 'auto';"; New = ';'; Expect = 'T4' }
    'MU4' = @{ File = 'carrello.aspx.vb'; Old = "lblPaymentSelectionMessage.Visible = True"; New = "lblPaymentSelectionMessage.Visible = False"; Expect = 'T3' }
}

try {
    Sync-Site
    Write-Host 'NOTE prima richiesta al LAB (compilazione)'
    $script:PlaceLabOrderNow = [bool]$PlaceLabOrder
    Invoke-Scenario
    if ($Mutants) {
        foreach ($k in $mutantTable.Keys) {
            if ($MutantFilter -and $k -notlike $MutantFilter) { continue }
            $mu = $mutantTable[$k]
            if ($null -eq $repoBytes[$mu.File]) { Assert-Step $k $false 'mutazione non applicabile (file assente)'; continue }
            $text = $utf8.GetString($repoBytes[$mu.File])
            $count = ([regex]::Matches($text, [regex]::Escape($mu.Old))).Count
            if ($count -ne 1) { Assert-Step $k $false ('mutazione non applicabile (' + $count + ')'); continue }
            if ($mu.ContainsKey('Order') -and -not $PlaceLabOrder) { Write-Host ('SKIP ' + $k + ' (serve -PlaceLabOrder: invia un ordine di prova sul LAB)'); continue }
            $script:PlaceLabOrderNow = $mu.ContainsKey('Order')
            Sync-Site
            $bytes = $utf8.GetBytes($text.Replace($mu.Old, $mu.New))
            if ($repoBytes[$mu.File].Length -ge 3 -and $repoBytes[$mu.File][0] -eq 0xEF) { $bytes = [byte[]](@(0xEF, 0xBB, 0xBF) + $utf8.GetBytes($text.TrimStart([char]0xFEFF).Replace($mu.Old, $mu.New))) }
            Write-Site $mu.File $bytes
            $saveFail = $script:fail; $saveChecks = $script:checks
            $out = & { Invoke-Scenario } 6>&1 | Out-String
            $killed = $out -match ('FAIL ' + [regex]::Escape($mu.Expect) + ' ')
            $script:fail = $saveFail; $script:checks = $saveChecks
            Assert-Step $k $killed ('mutazione presa da ' + $mu.Expect)
        }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); $fail++ } finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CHECKOUT_STEPS_FAIL'; exit 1 }
Write-Host 'CHECKOUT_STEPS_PASS'
