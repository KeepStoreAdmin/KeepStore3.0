[CmdletBinding()]
param(
    # Prova sul sito del LAB (utente di prova PROVA, azienda 1, listino 7): righe di prova in wishlist e nel carrello tolte alla fine.
    [switch]$Lab,
    # 390 per ultima: li si tocca il pulsante (senza spunte, Invio nella quantita, poi due spunte e aggiunta vera).
    [int[]]$Widths = @(320, 1280, 390)
)

# WISHLIST-MULTI-ADD-BUTTON-1A - nella wishlist il pulsante "Aggiungi selezionati" e un pulsante di testo (07/12/2026).
# Prima: asp:ImageButton con ~/Public/Images/aggiungiMultiplo.png, file assente nel repository e sul server di prova: si vedeva
# l'icona dell'immagine rotta con il testo del title, nome accessibile solo dal title. Dopo: asp:Button con testo, stesso gestore.
# Parte sorgente con mutazioni (sempre); parte -Lab: browser reale sul LAB. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }
$label = 'Aggiungi selezionati al carrello'

$vbSrc = Read-Repo 'wishlist.aspx.vb'
$aspxSrc = Read-Repo 'wishlist.aspx'

# S01 pulsante di testo che invia il modulo, senza validazione, con il gestore del batch; nessuna immagine-pulsante.
function Test-Button([string]$aspx) {
    $m = [regex]::Match((Flat $aspx), '<asp:Button [^>]*ID="Selezione_Multipla"[^>]*/>')
    if (-not $m.Success) { return $false }
    $t = $m.Value
    return ($t.Contains('Text="' + $label + '"') -and $t.Contains('CausesValidation="false"') -and $t.Contains('UseSubmitBehavior="true"') -and
        $t.Contains('OnClick="Selezione_Multipla_Click"') -and $t.Contains('CssClass="tf-btn btn-line"') -and
        -not $aspx.Contains('aggiungiMultiplo') -and -not ([regex]::IsMatch($aspx, '<asp:ImageButton [^>]*ID="Selezione_Multipla"')))
}
# S02 gestore con la firma di un Button (EventArgs), non di un ImageButton.
function Test-Handler([string]$vb) {
    return ((Flat $vb).Contains('Protected Sub Selezione_Multipla_Click(ByVal sender As Object, ByVal e As System.EventArgs)') -and
        -not $vb.Contains('Selezione_Multipla_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs)'))
}
Check (Test-Button $aspxSrc) 'S01 pulsante di testo Selezione_Multipla, nessuna immagine'
Check (Test-Handler $vbSrc) 'S02 gestore con EventArgs'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Button (Mutate $aspxSrc 'CausesValidation="false" UseSubmitBehavior="true"' 'UseSubmitBehavior="true"' 'M1')) 'M1 pulsante che valida'
    Detected (Test-Button (Mutate $aspxSrc 'OnClick="Selezione_Multipla_Click" ' '' 'M2')) 'M2 pulsante senza gestore'
    Detected (Test-Button (Mutate $aspxSrc ('Text="' + $label + '"') 'Text=""' 'M3')) 'M3 pulsante senza testo'
    Detected (Test-Handler (Mutate $vbSrc 'Selezione_Multipla_Click(ByVal sender As Object, ByVal e As System.EventArgs)' 'Selezione_Multipla_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs)' 'M4')) 'M4 gestore da ImageButton'
}

if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false)
    # LAB-PROVA-READERS-1A: lucchetto comune prima di ogni accesso al LAB, al browser o ai file del sito (anche chi entra come PROVA senza cambiarlo)
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { exit 1 }
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    . (Join-Path $repoRoot 'Tools\KeepStoreBrowserDriver.ps1')
    $uid = 5630; $loginId = 2154; $listino = 7
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { throw 'LAB_IDENTITY' }
    if ((Get-Scalar "SELECT CONCAT(id, '|', UtentiId) AS ksval FROM login WHERE id = $loginId;") -ne "$loginId|$uid") { throw 'LAB_TEST_USER_MISMATCH' }
    if ((Get-Scalar "SELECT Listino AS ksval FROM utenti WHERE id = $uid;") -ne [string]$listino) { throw 'LAB_TEST_LISTINO_CHANGED' }
    # 20063 e 14147 acquistabili (aggiunta vera di 2 e 1 pezzi; 14147 ha & e virgolette nel nome), 21959 senza pezzi.
    $fixture = @(20063, 14147, 21959); $addIds = @(20063, 14147); $addQty = @{ '20063' = '2'; '14147' = '1' }
    if ((Get-Scalar ("SELECT COUNT(*) AS ksval FROM carrello WHERE LoginId = $loginId AND ArticoliId IN (" + ($addIds -join ',') + ");")) -ne '0') { throw 'LAB_CART_ALREADY_HAS_ARTICLE' }
    $existing = @((Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;").Split(',') | Where-Object { $_ -ne '' })
    $toInsert = @($fixture | Where-Object { $existing -notcontains [string]$_ })
    $wlBefore = [int](Get-Scalar "SELECT COALESCE(MAX(id_wishlist),0) AS ksval FROM wishlist;")
    $cartMax = [int](Get-Scalar "SELECT COALESCE(MAX(id),0) AS ksval FROM carrello;")
    if ($wlBefore -le 0) { throw 'LAB_BASELINE_UNREADABLE' }
    # Quantita come intero (la colonna e decimale con 8 cifre), righe in ordine di articolo.
    function New-Cart() { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(ArticoliId, ':', TCId, ':', CAST(Qnt AS DECIMAL(18,4))) ORDER BY ArticoliId SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId AND id > $cartMax;") }
    function All-Cart() { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id, ':', ArticoliId, ':', TCId, ':', Qnt) ORDER BY id SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId;") }
    $cartBefore = All-Cart
    function Tap($b, [double]$x, [double]$y) {
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mousePressed'; x = $x; y = $y; button = 'left'; clickCount = 1 }
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseReleased'; x = $x; y = $y; button = 'left'; clickCount = 1 }
    }
    function Tap-Button($b) {
        $null = Invoke-KsJs $b "(function(){var m=document.querySelector('[id`$=""Selezione_Multipla""]');m.scrollIntoView({block:'center',behavior:'instant'});return 'OK'})()"
        Start-Sleep -Milliseconds 500
        $pos = [string](Invoke-KsJs $b "(function(){var m=document.querySelector('[id`$=""Selezione_Multipla""]');var b=m.getBoundingClientRect(),x=b.left+b.width/2,y=b.top+b.height/2,h=document.elementFromPoint(x,y);return x+'|'+y+'|'+(h===m?'IN':'OUT')})()")
        $p = $pos.Split('|')
        Tap $b ([double]$p[0]) ([double]$p[1])
        Start-Sleep -Seconds 3
        try { Wait-KsLoad $b 60 } catch { }
        return $p[2]
    }
    $barJs = @'
(function(){
 var vw=document.documentElement.clientWidth,m=document.querySelector('[id$="Selezione_Multipla"]');
 if(!m)return JSON.stringify({missing:true});
 var bar=m.closest('.ks-wl-actions'),b=m.getBoundingClientRect();
 var imgs=bar?[].slice.call(bar.querySelectorAll('img,input[type=image]')).length:-1;
 return JSON.stringify({vw:vw,docW:document.documentElement.scrollWidth,tag:m.tagName,type:m.type||'',value:m.value||'',l:b.left,r:b.right,w:b.width,h:b.height,imgs:imgs,
  ws:getComputedStyle(m).whiteSpace,sw:m.scrollWidth,cw:m.clientWidth});
})()
'@
    $restored = $false
    try {
        if ($toInsert.Count -gt 0) { $null = Invoke-Sql ("INSERT INTO wishlist (id_utente, id_articolo) VALUES " + (($toInsert | ForEach-Object { "($uid, $_)" }) -join ', ') + ";") -Write }
        foreach ($w in $Widths) {
            $b = if ($w -lt 768) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 844 -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 }
            try {
                Open-KsUrl $b ($base + '/login.aspx') 300 | Out-Null
                if ([bool](Invoke-KsJs $b '!!document.querySelector("#MainContent_tbPassword")')) {
                    Set-KsValue $b '#MainContent_tbUsername' $testUser
                    Set-KsValue $b '#MainContent_tbPassword' (Get-Secret)
                    Invoke-KsClick $b '#MainContent_btnLogin'
                    Start-Sleep -Seconds 2
                }
                Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 2
                $m = ([string](Invoke-KsJs $b $barJs)) | ConvertFrom-Json
                $vw = [double]$m.vw
                Write-Host ('  W' + $w + ' ' + ($m | ConvertTo-Json -Compress))
                Check (-not ($m.PSObject.Properties.Name -contains 'missing') -and $m.tag -eq 'INPUT' -and $m.type -eq 'submit' -and $m.value -eq $label -and [int]$m.imgs -eq 0) ('L01 ' + $w + ': pulsante di testo, nessuna immagine nella barra (' + $m.tag + ' ' + $m.type + ' ' + $m.value + ')')
                Check ([double]$m.h -ge 44 -and [double]$m.l -ge -0.5 -and [double]$m.r -le $vw + 0.5 -and [double]$m.docW -le $vw + 0.5 -and [double]$m.sw -le [double]$m.cw + 1) ('L02 ' + $w + ': alto almeno 44, dentro lo schermo, testo intero (' + [math]::Round([double]$m.w) + 'x' + [math]::Round([double]$m.h) + ' testo ' + $m.sw + '/' + $m.cw + ' da ' + [math]::Round([double]$m.l) + ' a ' + [math]::Round([double]$m.r) + ' su ' + $vw + ')')
                if ($w -eq 390) {
                    # Tocco vero senza spunte: il gestore gira e spiega; carrello invariato.
                    $hit = Tap-Button $b
                    $msg = [string](Invoke-KsJs $b "(function(){var e=document.querySelector('.ks-cart-message');return e?e.textContent.replace(/\s+/g,' ').trim():''})()")
                    Check ($hit -eq 'IN' -and $msg -match 'Seleziona almeno un prodotto' -and (New-Cart) -eq '') ('L03 tocco senza spunte: messaggio e carrello invariato (' + $hit + ' ' + $msg + ')')
                    # Invio nella quantita: consumato dalla guardia della wishlist (WISHLIST-QTY-ENTER-1A), non va ne alla ricerca ne al batch.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $foc = [string](Invoke-KsJs $b "(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=20063""]');var x=a.closest('tr');x.querySelector('input[type=checkbox]').checked=true;var q=x.querySelector('input.ks-qty');q.scrollIntoView({block:'center',behavior:'instant'});q.focus();return document.activeElement===q?'FOCUS':'NOFOCUS'})()")
                    $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; text = "`r" }
                    $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13 }
                    Start-Sleep -Seconds 3
                    try { Wait-KsLoad $b 30 } catch { }
                    $url = [string](Invoke-KsJs $b 'location.pathname')
                    Check ($foc -eq 'FOCUS' -and $url -eq '/wishlist.aspx' -and (New-Cart) -eq '' -and (All-Cart) -eq $cartBefore) ('L06 Invio nella quantita: stessa pagina e carrello invariato (' + $foc + ' -> ' + $url + ')')
                    # Tocco vero con due articoli acquistabili spuntati e quantita diverse: aggiunta vera di entrambi.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $setJs = "(function(){var q={'20063':'2','14147':'1'},n=0;Object.keys(q).forEach(function(k){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id='+k+'""]');if(!a)return;var x=a.closest('tr');x.querySelector('input[type=checkbox]').checked=true;x.querySelector('input.ks-qty').value=q[k];n++});return String(n)})()"
                    $ticked = [string](Invoke-KsJs $b $setJs)
                    $hit = Tap-Button $b
                    $exp = '14147:-1:1.0000;20063:-1:2.0000'
                    Check ($ticked -eq '2' -and $hit -eq 'IN' -and (New-Cart) -eq $exp) ('L04 tocco con due spunte e quantita 2 e 1: entrambi nel carrello (' + $ticked + ' ' + $hit + ' ' + (New-Cart) + ')')
                }
            } finally { Stop-KsBrowser $b }
        }
    } finally {
        $null = Invoke-Sql ("DELETE FROM carrello WHERE id > $cartMax AND LoginId = $loginId AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        $null = Invoke-Sql ("DELETE FROM wishlist WHERE id_wishlist > $wlBefore AND id_utente = $uid AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        $final = (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;")
        $restored = ($final -eq ($existing -join ',') -and (All-Cart) -eq $cartBefore)
        Close-LabSite
    }
    Check $restored 'L05 ripristino: wishlist e carrello di PROVA come prima'
    foreach ($e in $e2e) { $failures.Add($e) }
}

Write-Host ('Test-WishlistMultiAddButton: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
