[CmdletBinding()]
param(
    # Prova sul sito del LAB (utente di prova PROVA, azienda 1, listino 7): righe di prova in wishlist e nel carrello tolte alla fine.
    [switch]$Lab,
    # 390 per ultima: li anche il caso della wishlist vuota.
    [int[]]$Widths = @(1280, 390)
)

# WISHLIST-FORM-STATE-1A - nella wishlist, dopo un'aggiunta rifiutata o una rimozione, quantita e spunte restano quelle scelte
# e il messaggio si vede anche quando la wishlist e vuota (07/12/2026).
# Prima: la pagina ricollega la tabella a ogni richiesta (LoadComplete) e quantita e spunte tornavano a 1 / non spuntate; il messaggio
# stava in phTable, nascosto con 0 righe. Parte sorgente con mutazioni (sempre); parte -Lab: browser reale sul LAB. Solo ASCII.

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
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }

$vbSrc = Read-Repo 'wishlist.aspx.vb'
$aspxSrc = Read-Repo 'wishlist.aspx'

# Parte sorgente: S01-S06 sul file reale, poi ogni mutazione deve farne fallire almeno uno.
function Get-SourceFailures([string]$vb, [string]$aspx) {
    $f = New-Object System.Collections.Generic.List[string]
    $bind = Flat (Get-Block $vb 'Private Sub BindWishlistDeterministically()' 'End Sub')
    $cap = Flat (Get-Block $vb 'Private Sub CaptureWishlistPostedState()' 'End Sub')
    $rdb = Flat (Get-Block $vb 'Protected Sub GridView1_RowDataBound(' 'End Sub')
    $rest = Flat (Get-Block $vb 'Private Sub RestoreWishlistPostedState(' 'End Sub')
    $show = Flat (Get-Block $vb 'Private Sub ShowWishlistFeedback(' 'End Sub')
    $single = Flat (Get-Block $vb 'Protected Sub ImageButton1_Click(' 'End Sub')
    $multi = Flat (Get-Block $vb 'Protected Sub Selezione_Multipla_Click(' 'End Sub')
    # S01 cattura una volta, prima del primo DataBind; la mappa non si tocca nel bind (vale per tutti e due i DataBind).
    $i = $bind.IndexOf('CaptureWishlistPostedState()'); $j = $bind.IndexOf('Me.GridView1.DataBind()')
    if (-not ($i -ge 0 -and $j -gt $i -and [regex]::Matches($bind, 'CaptureWishlistPostedState\(\)').Count -eq 1 -and $bind -notmatch '_wishlistPostedState\s*=')) { $f.Add('S01') }
    # S02 solo su postback e senza esito non confermato, dai controlli postati delle righe.
    if (-not ($cap.Contains('If Not IsPostBack OrElse Not _wishlistKeepPostedState Then Return') -and $cap.Contains('For Each row As GridViewRow In Me.GridView1.Rows') -and
        $cap.Contains('"lblID"') -and $cap.Contains('"tbQuantita"') -and $cap.Contains('"CheckBox_SelezioneMultipla"') -and $cap.Contains('_wishlistPostedState = state'))) { $f.Add('S02') }
    # S03 un articolo presente due volte non si ripristina affatto.
    if (-not ($cap.Contains('If repeated.Contains(articleId) Then Continue For') -and $cap.Contains('If state.ContainsKey(articleId) Then state.Remove(articleId) : repeated.Add(articleId) : Continue For'))) { $f.Add('S03') }
    # S04 ripristino solo nel ramo acquistabile, per id articolo, senza consumare la mappa.
    if (-not ($rdb.Contains('If IsWishlistRowPurchasable(e.Row.DataItem) Then RestoreWishlistPostedState(e.Row.DataItem, qty, pick) Return End If') -and
        [regex]::Matches($rdb, 'RestoreWishlistPostedState').Count -eq 1 -and $rest.Contains('_wishlistPostedState.TryGetValue(UiData.Int(dataItem, "id"), posted)') -and
        $rest.Contains('qty.Text = posted.Key') -and $rest.Contains('pick.Checked = posted.Value') -and $rest -notmatch '_wishlistPostedState\s*=|\.Remove\(|\.Clear\(')) { $f.Add('S04') }
    # S05 esito non confermato: nessun ripristino, in tutti e due i gestori.
    foreach ($h in @($single, $multi)) { if (-not $h.Contains('If outcome = WishlistCartOutcome.Unconfirmed Then _wishlistKeepPostedState = False')) { $f.Add('S05') } }
    # S06 messaggio in phFeedback (fuori da phTable, prima di phEmpty), pagina in alto dopo il messaggio.
    $pf = $aspx.IndexOf('<asp:PlaceHolder ID="phFeedback" runat="server"'); $pe = $aspx.IndexOf('<asp:PlaceHolder ID="phEmpty"')
    if (-not ($show.Contains('Me.phFeedback.Controls.Add(feedback)') -and -not $show.Contains('phTable') -and $show.Contains('Me.MaintainScrollPositionOnPostBack = False') -and $pf -ge 0 -and $pe -gt $pf)) { $f.Add('S06') }
    return $f.ToArray()
}
$real = @(Get-SourceFailures $vbSrc $aspxSrc)
foreach ($code in @('S01', 'S02', 'S03', 'S04', 'S05', 'S06')) { Check (-not ($real -contains $code)) ($code + ' sorgente') }
if ($real.Count -eq 0) {
    $mutants = [ordered]@{
        'M1 ripristino anche sulle righe spente' = (Mutate $vbSrc 'If IsWishlistRowPurchasable(e.Row.DataItem) Then' ("RestoreWishlistPostedState(e.Row.DataItem, qty, pick)`n        If IsWishlistRowPurchasable(e.Row.DataItem) Then") 'M1')
        'M2 messaggio in phTable' = (Mutate $vbSrc 'Me.phFeedback.Controls.Add(feedback)' 'Me.phTable.Controls.AddAt(0, feedback)' 'M2')
        'M3 cattura dopo il DataBind' = (Mutate (Mutate $vbSrc "        CaptureWishlistPostedState()`n" '' 'M3a') '        _wishlistBindingCompleted = True' ("        CaptureWishlistPostedState()`n        _wishlistBindingCompleted = True") 'M3b')
        'M4 ripristino anche su esito non confermato' = (Mutate $vbSrc 'If outcome = WishlistCartOutcome.Unconfirmed Then _wishlistKeepPostedState = False' '' 'M4')
        'M5 mappa svuotata dopo il primo bind' = (Mutate $vbSrc '        Me.GridView1.DataBind()' ("        Me.GridView1.DataBind()`n        _wishlistPostedState = Nothing") 'M5')
        'M6 duplicati non esclusi' = (Mutate $vbSrc 'If state.ContainsKey(articleId) Then state.Remove(articleId) : repeated.Add(articleId) : Continue For' '' 'M6')
        'M7 scroll mantenuto' = (Mutate $vbSrc 'Me.MaintainScrollPositionOnPostBack = False' '' 'M7')
        'M8 cattura anche su GET' = (Mutate $vbSrc 'If Not IsPostBack OrElse Not _wishlistKeepPostedState Then Return' 'If Not _wishlistKeepPostedState Then Return' 'M8')
    }
    foreach ($k in $mutants.Keys) { Check (@(Get-SourceFailures $mutants[$k] $aspxSrc).Count -gt 0) ($k + ' rifiutata') }
    Check (@(Get-SourceFailures $vbSrc ($aspxSrc.Replace('<asp:PlaceHolder ID="phFeedback" runat="server" />', ''))).Count -gt 0) 'M9 senza phFeedback nella pagina rifiutata'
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
    # 20063 (4 pezzi netti) e 14147 (2) acquistabili, 21959 senza pezzi.
    $fixture = @(20063, 14147, 21959)
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM carrello WHERE LoginId = $loginId AND ArticoliId IN (20063, 14147);") -ne '0') { throw 'LAB_CART_ALREADY_HAS_ARTICLE' }
    if ((Get-Scalar "SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION) AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'wishlist';") -ne 'id_wishlist,id_utente,id_articolo') { throw 'LAB_WISHLIST_COLUMNS_CHANGED' }
    function Wl-Rows() { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id_wishlist, ':', id_utente, ':', id_articolo) ORDER BY id_wishlist SEPARATOR ';'), '') AS ksval FROM wishlist WHERE id_utente = $uid;") }
    $wlRowsBefore = Wl-Rows
    # Ripristino fedele: tutte le righe di PROVA tolte e rimesse con il loro id_wishlist (la tabella ha solo queste tre colonne).
    function Restore-Wishlist() {
        $null = Invoke-Sql ("DELETE FROM wishlist WHERE id_utente = $uid AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        $orig = @($wlRowsBefore.Split(';') | Where-Object { $_ -ne '' })
        if ($orig.Count -gt 0) { $null = Invoke-Sql ("INSERT INTO wishlist (id_wishlist, id_utente, id_articolo) VALUES " + (($orig | ForEach-Object { $p = $_.Split(':'); '(' + [int]$p[0] + ', ' + [int]$p[1] + ', ' + [int]$p[2] + ')' }) -join ', ') + ";") -Write }
    }
    $existing = @((Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;").Split(',') | Where-Object { $_ -ne '' })
    $wlBefore = [int](Get-Scalar "SELECT COALESCE(MAX(id_wishlist),0) AS ksval FROM wishlist;")
    $cartMax = [int](Get-Scalar "SELECT COALESCE(MAX(id),0) AS ksval FROM carrello;")
    if ($wlBefore -le 0) { throw 'LAB_BASELINE_UNREADABLE' }
    function All-Cart() { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT(id, ':', ArticoliId, ':', TCId, ':', Qnt) ORDER BY id SEPARATOR ';'), '') AS ksval FROM carrello WHERE LoginId = $loginId;") }
    function Ensure-Fixture() {
        $have = @((Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;").Split(',') | Where-Object { $_ -ne '' })
        $miss = @($fixture | Where-Object { $have -notcontains [string]$_ })
        if ($miss.Count -gt 0) { $null = Invoke-Sql ("INSERT INTO wishlist (id_utente, id_articolo) VALUES " + (($miss | ForEach-Object { "($uid, $_)" }) -join ', ') + ";") -Write }
    }
    $cartBefore = All-Cart
    function Tap($b, [double]$x, [double]$y) {
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mousePressed'; x = $x; y = $y; button = 'left'; clickCount = 1 }
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseReleased'; x = $x; y = $y; button = 'left'; clickCount = 1 }
    }
    # Tocco vero sull'elemento trovato da $sel (espressione JS che restituisce l'elemento), poi attesa del caricamento.
    function Tap-Element($b, [string]$sel) {
        $null = Invoke-KsJs $b ("(function(){var m=" + $sel + ";m.scrollIntoView({block:'center',behavior:'instant'});return 'OK'})()")
        Start-Sleep -Milliseconds 500
        $pos = [string](Invoke-KsJs $b ("(function(){var m=" + $sel + ";var b=m.getBoundingClientRect(),x=b.left+b.width/2,y=b.top+b.height/2,h=document.elementFromPoint(x,y);return x+'|'+y+'|'+(h&&(h===m||m.contains(h))?'IN':'OUT')})()"))
        $p = $pos.Split('|')
        Tap $b ([double]$p[0]) ([double]$p[1])
        Start-Sleep -Seconds 3
        try { Wait-KsLoad $b 60 } catch { }
        return $p[2]
    }
    $rowJs = "(function(k){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id='+k+'""]');return a?a.closest('tr'):null})"
    # Imposta quantita e spunta delle righe: mappa id -> [quantita, spuntata].
    function Set-Rows($b, [string]$mapJs) {
        return [string](Invoke-KsJs $b ("(function(){var row=" + $rowJs + ",m=" + $mapJs + ",n=0;Object.keys(m).forEach(function(k){var r=row(k);if(!r)return;var q=r.querySelector('input.ks-qty'),c=r.querySelector('input[type=checkbox]');if(m[k][2]){q.disabled=false;c.disabled=false}q.value=m[k][0];c.checked=m[k][1];n++});return String(n)})()"))
    }
    $stateJs = "(function(){var row=" + $rowJs + ";function s(k){var r=row(k);if(!r)return null;var q=r.querySelector('input.ks-qty'),c=r.querySelector('input[type=checkbox]');return {q:q.value,t:c.checked,off:c.disabled}}var e=document.querySelector('.ks-cart-message');return JSON.stringify({path:location.pathname,a:s(20063),b:s(14147),c:s(21959),msg:e?e.textContent.replace(/\s+/g,' ').trim():'',shown:!!(e&&e.offsetParent),inview:!!(e&&e.offsetParent&&e.getBoundingClientRect().top>=0&&e.getBoundingClientRect().bottom<=innerHeight),y:Math.round(scrollY),top:e?Math.round(e.getBoundingClientRect().top):null})})()"
    $restored = $false
    try {
        Ensure-Fixture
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
                # A. "Aggiungi selezionati" rifiutato (9999 pezzi): spunte e quantita restano, carrello invariato.
                Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                $n = Set-Rows $b "{'20063':['9999',true],'14147':['2',true]}"
                $hit = Tap-Element $b "document.querySelector('[id`$=""Selezione_Multipla""]')"
                $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                Check ($n -eq '2' -and $hit -eq 'IN' -and $s.path -eq '/wishlist.aspx' -and $s.msg -match 'Disponibilit. insufficiente' -and $s.inview -and
                    $s.a.q -eq '9999' -and $s.a.t -eq $true -and $s.b.q -eq '2' -and $s.b.t -eq $true -and $s.c.t -eq $false -and $s.c.off -eq $true -and (All-Cart) -eq $cartBefore) ('L01 ' + $w + ' batch rifiutato: messaggio, spunte e quantita come scelte (' + ($s | ConvertTo-Json -Compress) + ')')
                # B. Carrello della riga con quantita non valida: la quantita scritta resta, le altre righe pure.
                Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                $n = Set-Rows $b "{'20063':['1,5',false],'14147':['3',true]}"
                $hit = Tap-Element $b ($rowJs + "(20063).querySelector('input[type=image]')")
                $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                Check ($n -eq '2' -and $hit -eq 'IN' -and $s.msg -match 'Quantit. non valida' -and $s.inview -and
                    $s.a.q -eq '1,5' -and $s.a.t -eq $false -and $s.b.q -eq '3' -and $s.b.t -eq $true -and (All-Cart) -eq $cartBefore) ('L02 ' + $w + ' carrello della riga con 1,5: messaggio e scelte invariate (' + ($s | ConvertTo-Json -Compress) + ')')
                # C. X sulla prima riga (14147): 20063 cambia posizione e tiene le sue scelte; 21959 spenta, riaccesa e spuntata nel browser
                #    (modulo vecchio o manomesso), torna spenta, 1 e non spuntata.
                Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                $n = Set-Rows $b "{'20063':['3',true],'21959':['5',true,true]}"
                $hit = Tap-Element $b ($rowJs + "(14147).querySelector('td.wishlist-item_remove > a')")
                $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                $gone = Get-Scalar "SELECT COUNT(*) AS ksval FROM wishlist WHERE id_utente = $uid AND id_articolo = 14147;"
                Check ($n -eq '2' -and $hit -eq 'IN' -and $gone -eq '0' -and $null -eq $s.b -and $s.a.q -eq '3' -and $s.a.t -eq $true -and
                    $s.c.q -eq '1' -and $s.c.t -eq $false -and $s.c.off -eq $true -and (All-Cart) -eq $cartBefore) ('L03 ' + $w + ' X sulla prima riga: scelte delle righe rimaste per articolo, riga spenta non ripristinata (' + $gone + ' ' + ($s | ConvertTo-Json -Compress) + ')')
                Ensure-Fixture
                if ($w -lt 768) {
                    # D1. Pagina con righe, wishlist svuotata altrove (DB), clic senza spunte: il messaggio si vede, carrello invariato.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $null = Invoke-Sql ("DELETE FROM wishlist WHERE id_utente = $uid AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
                    $hit = Tap-Element $b "document.querySelector('[id`$=""Selezione_Multipla""]')"
                    $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                    Check ($hit -eq 'IN' -and $s.msg -match 'Seleziona almeno un prodotto' -and $s.inview -and (All-Cart) -eq $cartBefore) ('L04b pagina vecchia, wishlist svuotata altrove: messaggio visibile (' + ($s | ConvertTo-Json -Compress) + ')')
                    # D2. Wishlist vuota, "Aggiungi selezionati": il messaggio si vede.
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $hit = Tap-Element $b "document.querySelector('[id`$=""Selezione_Multipla""]')"
                    $s = ([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json
                    Check ($hit -eq 'IN' -and $s.msg -match 'Seleziona almeno un prodotto' -and $s.inview -and (All-Cart) -eq $cartBefore) ('L04 wishlist vuota, Aggiungi selezionati: messaggio visibile (' + ($s | ConvertTo-Json -Compress) + ')')
                    Restore-Wishlist
                    Ensure-Fixture
                }
            } finally { Stop-KsBrowser $b }
        }
    } finally {
        $null = Invoke-Sql ("DELETE FROM carrello WHERE id > $cartMax AND LoginId = $loginId AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        Restore-Wishlist
        $restored = ((Wl-Rows) -eq $wlRowsBefore -and (All-Cart) -eq $cartBefore)
        Close-LabSite
    }
    Check $restored 'L05 ripristino: wishlist e carrello di PROVA come prima'
    foreach ($e in $e2e) { $failures.Add($e) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-WishlistFormState: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
