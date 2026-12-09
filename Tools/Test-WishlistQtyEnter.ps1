[CmdletBinding()]
param(
    # Prova sul sito del LAB (utente di prova PROVA, azienda 1, listino 7): righe di prova in wishlist e nel carrello tolte alla fine.
    [switch]$Lab,
    # 390 per ultima: li Invio sul pulsante "Aggiungi selezionati" aggiunge davvero (poi si ripristina il carrello).
    [int[]]$Widths = @(1280, 390)
)

# WISHLIST-QTY-ENTER-1A - nella wishlist Invio nella quantita o sulla casella non apre piu il catalogo (07/12/2026).
# Prima: l'invio implicito del modulo andava al primo submit, la ricerca dell'intestazione (btnSearch, ks-page-flags.js resolveSearch
# con ricerca vuota): si apriva il catalogo e spunte e quantita si perdevano. Dopo: uno script in linea della wishlist consuma Invio
# sulla quantita e sulla casella delle righe (come CATALOG-QTY-ENTER-1A nel catalogo); nessuna aggiunta al carrello.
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

$aspxSrc = Read-Repo 'wishlist.aspx'

# S01 script in linea dopo la tabella, un solo ascoltatore sulla tabella, Invio consumato su quantita e casella delle righe.
function Test-Guard([string]$aspx) {
    $m = [regex]::Match($aspx, '(?s)<script id="ksWishlistEnterGuard">(.*?)</script>')
    if (-not $m.Success) { return $false }
    $js = Flat $m.Groups[1].Value
    $grid = $aspx.IndexOf('<asp:GridView ID="GridView1"')
    $pd = $js.IndexOf('event.preventDefault();')
    $match = $js.IndexOf('if (!target || !target.matches || !target.matches(guard)) return;')
    return ($grid -ge 0 -and $m.Index -gt $grid -and
        $js.Contains("var table = document.querySelector('.ks-myaccount table.tf-table-wishlist');") -and
        $js.Contains("if (!table || table.getAttribute('data-ks-enter-guard') === '1') return;") -and
        $js.Contains("var guard = 'td.wishlist-item_action input.ks-qty, td.wishlist-item_action input[type=checkbox]';") -and
        $js.Contains("table.addEventListener('keydown', function (event) {") -and
        $js.Contains("if (event.key !== 'Enter' && event.keyCode !== 13) return;") -and
        $js.Contains('if (event.isComposing || event.keyCode === 229) return;') -and
        $js.Contains('if (event.defaultPrevented) return;') -and
        $match -ge 0 -and $pd -gt $match -and -not $js.Contains('shiftKey') -and -not $js.Contains('ctrlKey') -and -not $js.Contains('altKey') -and -not $js.Contains('.repeat'))
}
Check (Test-Guard $aspxSrc) 'S01 script della wishlist che consuma Invio su quantita e casella'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Guard (Mutate $aspxSrc '            event.preventDefault();' '' 'M1')) 'M1 nessun preventDefault'
    Detected (Test-Guard (Mutate $aspxSrc "var guard = 'td.wishlist-item_action input.ks-qty, td.wishlist-item_action input[type=checkbox]';" "var guard = 'td.wishlist-item_action input[type=checkbox]';" 'M2')) 'M2 solo la casella'
    Detected (Test-Guard (Mutate $aspxSrc 'if (event.defaultPrevented) return;' 'if (event.defaultPrevented || event.shiftKey) return;' 'M3')) 'M3 Invio con Maiusc lasciato passare'
    Detected (Test-Guard (Mutate $aspxSrc "var guard = 'td.wishlist-item_action input.ks-qty, td.wishlist-item_action input[type=checkbox]';" "var guard = 'td.wishlist-item_action input.ks-qty';" 'M4')) 'M4 solo la quantita'
    Detected (Test-Guard (Mutate $aspxSrc "var guard = 'td.wishlist-item_action input.ks-qty, td.wishlist-item_action input[type=checkbox]';" "var guard = 'td.wishlist-item_action input';" 'M5')) 'M5 tutti gli input della riga (anche il carrello)'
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
    # 20063 e 14147 acquistabili, 21959 senza pezzi.
    $fixture = @(20063, 14147, 21959); $addId = 20063
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM carrello WHERE LoginId = $loginId AND ArticoliId IN (20063, 14147);") -ne '0') { throw 'LAB_CART_ALREADY_HAS_ARTICLE' }
    $existing = @((Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;").Split(',') | Where-Object { $_ -ne '' })
    $toInsert = @($fixture | Where-Object { $existing -notcontains [string]$_ })
    $wlBefore = [int](Get-Scalar "SELECT COALESCE(MAX(id_wishlist),0) AS ksval FROM wishlist;")
    $cartMax = [int](Get-Scalar "SELECT COALESCE(MAX(id),0) AS ksval FROM carrello;")
    if ($wlBefore -le 0) { throw 'LAB_BASELINE_UNREADABLE' }
    function New-Cart() { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(ArticoliId, ':', TCId, ':', CAST(Qnt AS DECIMAL(18,4))) ORDER BY ArticoliId SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId AND id > $cartMax;") }
    function All-Cart() { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id, ':', ArticoliId, ':', TCId, ':', Qnt) ORDER BY id SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId;") }
    $cartBefore = All-Cart
    function Press-Enter($b, [int]$modifiers) {
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; text = "`r"; modifiers = $modifiers }
        $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; modifiers = $modifiers }
        Start-Sleep -Seconds 3
        try { Wait-KsLoad $b 30 } catch { }
    }
    # Prepara la pagina: 20063 spuntata con quantita 3, 14147 non spuntata con quantita 2; mette a fuoco il controllo richiesto.
    $prepJs = @'
(function(id,kind,q1,t1){
 function row(k){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*="id='+k+'"]');return a?a.closest('tr'):null}
 var r1=row(20063),r2=row(14147);if(!r1||!r2)return 'NOROW';
 r1.querySelector('input[type=checkbox]').checked=t1;r1.querySelector('input.ks-qty').value=q1;
 r2.querySelector('input[type=checkbox]').checked=false;r2.querySelector('input.ks-qty').value='2';
 var el=row(id).querySelector(kind==='qty'?'input.ks-qty':'input[type=checkbox]');
 el.scrollIntoView({block:'center',behavior:'instant'});el.focus();window.__ksF=el.id;
 window.__ksT=performance.timeOrigin;return document.activeElement===el?'FOCUS':'NOFOCUS';
})(__ID__,'__KIND__','__Q1__',__T1__)
'@
    $stateJs = @'
(function(){
 function row(k){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*="id='+k+'"]');return a?a.closest('tr'):null}
 var r1=row(20063),r2=row(14147);
 return JSON.stringify({same:window.__ksT===performance.timeOrigin,path:location.pathname+location.search,
  t1:r1?r1.querySelector('input[type=checkbox]').checked:null,q1:r1?r1.querySelector('input.ks-qty').value:null,
  t2:r2?r2.querySelector('input[type=checkbox]').checked:null,q2:r2?r2.querySelector('input.ks-qty').value:null,
  act:document.activeElement?(document.activeElement.id||document.activeElement.tagName):'',exp:window.__ksF||''});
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
                # Casi: quantita spuntata (3, vuota, non numerica), quantita non spuntata con Maiusc, Invio ripetuto, casella spuntata e no.
                $cases = @(
                    @{ id = 20063; kind = 'qty'; mod = 0; q1 = '3'; t1 = 'true'; rep = $false; name = 'quantita spuntata' },
                    @{ id = 20063; kind = 'qty'; mod = 0; q1 = ''; t1 = 'true'; rep = $false; name = 'quantita vuota' },
                    @{ id = 20063; kind = 'qty'; mod = 0; q1 = 'abc'; t1 = 'true'; rep = $true; name = 'quantita non numerica, Invio ripetuto' },
                    @{ id = 14147; kind = 'qty'; mod = 8; q1 = '3'; t1 = 'true'; rep = $false; name = 'quantita non spuntata con Maiusc' },
                    @{ id = 20063; kind = 'cb'; mod = 0; q1 = '3'; t1 = 'true'; rep = $false; name = 'casella spuntata' },
                    @{ id = 20063; kind = 'cb'; mod = 2; q1 = '3'; t1 = 'false'; rep = $false; name = 'casella non spuntata con Ctrl' })
                foreach ($case in $cases) {
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $foc = [string](Invoke-KsJs $b ($prepJs.Replace('__ID__', [string]$case.id).Replace('__KIND__', $case.kind).Replace('__Q1__', $case.q1).Replace('__T1__', $case.t1)))
                    if ($case.rep) { $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = 'Enter'; code = 'Enter'; windowsVirtualKeyCode = 13; text = "`r" } }
                    Press-Enter $b $case.mod
                    $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                    $ok = ($foc -eq 'FOCUS' -and $s.same -eq $true -and $s.path -eq '/wishlist.aspx' -and [string]$s.t1 -eq $case.t1 -and $s.q1 -eq $case.q1 -and $s.t2 -eq $false -and $s.q2 -eq '2' -and $s.act -eq $s.exp -and (All-Cart) -eq $cartBefore)
                    Check $ok ('L01 ' + $w + ' Invio su ' + $case.name + ': stessa pagina, scelte, fuoco e carrello invariati (' + $foc + ' ' + ($s | ConvertTo-Json -Compress) + ')')
                }
                # Spazio sulla casella la cambia ancora.
                Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                $null = Invoke-KsJs $b ($prepJs.Replace('__ID__', '20063').Replace('__KIND__', 'cb').Replace('__Q1__', '3').Replace('__T1__', 'false'))
                $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = ' '; code = 'Space'; windowsVirtualKeyCode = 32; text = ' ' }
                $null = Invoke-KsCdp $b 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = ' '; code = 'Space'; windowsVirtualKeyCode = 32 }
                Start-Sleep -Milliseconds 500
                $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                Check ($s.same -eq $true -and $s.t1 -eq $true) ('L05 ' + $w + ' Spazio sulla casella: spuntata (' + ($s | ConvertTo-Json -Compress) + ')')
                if ($w -ge 1200) {
                    # Controllo che resta: Invio nella ricerca dell'intestazione porta ai risultati.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $null = Invoke-KsJs $b "(function(){var i=document.getElementById('tbCerca');i.focus();i.value='cavo';return 'OK'})()"
                    Press-Enter $b 0
                    $href = [string](Invoke-KsJs $b 'location.pathname + location.search')
                    Check ($href -match '^/articoli\.aspx' -and $href -match 'cavo') ('L02 Invio nella ricerca dell intestazione: risultati (' + $href + ')')
                    # Controllo che resta: Invio sul carrello della riga aggiunge la quantita della riga.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $null = Invoke-KsJs $b ($prepJs.Replace('__ID__', '20063').Replace('__KIND__', 'qty').Replace('__Q1__', '3').Replace('__T1__', 'false'))
                    $null = Invoke-KsJs $b "(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=20063""]');var m=a.closest('tr').querySelector('input[type=image]');m.focus();return document.activeElement===m?'FOCUS':'NOFOCUS'})()"
                    Press-Enter $b 0
                    Check ((New-Cart) -eq ([string]$addId + ':-1:3.0000')) ('L06 Invio sul carrello della riga: 3 pezzi di 20063 nel carrello (' + (New-Cart) + ')')
                    $null = Invoke-Sql ("DELETE FROM carrello WHERE id > $cartMax AND LoginId = $loginId AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
                } else {
                    # Controllo che resta: Invio sul pulsante "Aggiungi selezionati" con una spunta aggiunge davvero.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $null = Invoke-KsJs $b ($prepJs.Replace('__ID__', '20063').Replace('__KIND__', 'qty').Replace('__Q1__', '3').Replace('__T1__', 'true'))
                    $null = Invoke-KsJs $b "(function(){var m=document.querySelector('[id`$=""Selezione_Multipla""]');m.scrollIntoView({block:'center',behavior:'instant'});m.focus();return document.activeElement===m?'FOCUS':'NOFOCUS'})()"
                    Press-Enter $b 0
                    Check ((New-Cart) -eq ([string]$addId + ':-1:3.0000')) ('L03 Invio su Aggiungi selezionati: 3 pezzi di 20063 nel carrello (' + (New-Cart) + ')')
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
    Check $restored 'L04 ripristino: wishlist e carrello di PROVA come prima'
    foreach ($e in $e2e) { $failures.Add($e) }
}

Write-Host ('Test-WishlistQtyEnter: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
