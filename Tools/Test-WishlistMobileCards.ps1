[CmdletBinding()]
param(
    # Prova sul sito del LAB (utente di prova PROVA, azienda 1, listino 7): righe di prova in wishlist tolte alla fine.
    [switch]$Lab,
    # 390 per ultima: li si tocca la X di 22070 (rimozione vera).
    [int[]]$Widths = @(320, 360, 430, 768, 1024, 1280, 390)
)

# WISHLIST-MOBILE-CARDS-1A - la wishlist sul telefono senza scorrimento orizzontale (06/12/2026).
# Prima: sotto 992 px la tabella del tema scorreva in orizzontale (disponibilita, quantita e carrello fuori dallo schermo),
# intestazioni vuote e nel corpo, controlli con lo stesso nome su ogni riga, tocco sulla X annullato da main.js
# (deleteFile: $(".remove") con preventDefault). Dopo: thead vero, schede solo per le righe di dati (ks-wl-row),
# nomi con l'articolo, aree di tocco di 44 px, icona senza la classe remove.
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
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}
function Flat([string]$s) { return [regex]::Replace($s, '\s+', ' ') }
$aGrave = [string][char]0xE0
$cardSel = '.ks-myaccount .tf-table-wishlist > tbody > tr.ks-wl-row'

$vbSrc = Read-Repo 'wishlist.aspx.vb'
$aspxSrc = Read-Repo 'wishlist.aspx'

# S01 intestazioni in un thead vero, dopo ogni bind (PreRender); pager in basso (predefinito).
function Test-Thead([string]$vb, [string]$aspx) {
    $pre = Flat (Get-Block $vb 'Protected Sub GridView1_PreRender(' 'End Sub')
    return ($pre.Contains('Me.lblLinee.Text = Me.GridView1.PageSize') -and $pre.Contains('Me.GridView1.UseAccessibleHeader = True') -and
        $pre.Contains('If Me.GridView1.HeaderRow IsNot Nothing Then Me.GridView1.HeaderRow.TableSection = TableRowSection.TableHeader') -and
        -not (Flat $aspx).Contains('Position="Top'))
}
# S02 marcatore delle sole righe di dati; nessuna classe wishlist-item del template (main.js toglie la riga dal DOM).
function Test-RowMarker([string]$aspx) {
    $f = Flat $aspx
    return ($f.Contains('<RowStyle CssClass="ks-wl-row" />') -and -not $f.Contains('CssClass="wishlist-item"'))
}
# S03 icona della X senza la classe remove (preventDefault di main.js) e nascosta ai lettori di schermo.
function Test-Icon([string]$aspx) {
    $f = Flat $aspx
    return ($f.Contains('Text="<i class=''icon-close'' aria-hidden=''true''></i>"') -and -not $f.Contains('icon-close remove'))
}
# S04 nomi con l'articolo su rimuovi, quantita, casella (sull'input) e carrello, prima del ritorno delle righe acquistabili;
# riga spenta con il nome nell'alternativa del pulsante.
function Test-Names([string]$vb) {
    $fn = Flat (Get-Block $vb 'Protected Sub GridView1_RowDataBound(' 'End Sub')
    $ret = $fn.IndexOf('If IsWishlistRowPurchasable(e.Row.DataItem) Then RestoreWishlistPostedState(e.Row.DataItem, qty, pick) Return End If')
    $lines = @('Dim name As String = WishlistRowName(e.Row.DataItem)',
        'If remove IsNot Nothing Then remove.Attributes("aria-label") = "Rimuovi " & name & " dalla wishlist"',
        ('If qty IsNot Nothing Then qty.Attributes("aria-label") = "Quantit' + $aGrave + ' di " & name'),
        'If pick IsNot Nothing Then pick.InputAttributes("aria-label") = "Seleziona " & name',
        'If buy IsNot Nothing Then buy.AlternateText = "Aggiungi " & name & " al carrello"')
    foreach ($l in $lines) { $i = $fn.IndexOf($l); if ($i -lt 0 -or $ret -lt 0 -or $i -gt $ret) { return $false } }
    $nameFn = Flat (Get-Block $vb 'Private Shared Function WishlistRowName(' 'End Function')
    return ($fn.IndexOf('buy.AlternateText = name & " non disponibile"') -gt $ret -and -not $fn.Contains('buy.AlternateText = "Non disponibile"') -and
        $nameFn.Contains('DataBinder.Eval(dataItem, "Descrizione1")') -and $nameFn.Contains('If name.Length = 0 Then Return "articolo"'))
}
# S05 link dell'immagine fuori dal tab e dai lettori (doppione del link del nome), immagine decorativa.
function Test-Image([string]$aspx) {
    $f = Flat $aspx
    return ($f.Contains('<asp:HyperLink ID="HyperLink3" runat="server" aria-hidden="true" TabIndex="-1"') -and
        $f.Contains('<img alt="" class="lazyload"') -and -not $f.Contains('<img alt="Image"'))
}
# S06 intestazioni scritte e casella con etichetta costante.
function Test-Headers([string]$aspx) {
    $f = Flat $aspx
    return ($f.Contains('<asp:TemplateField HeaderText="Prodotto">') -and $f.Contains('<asp:TemplateField HeaderText="Prezzo">') -and
        $f.Contains('<asp:TemplateField HeaderText="Disponibilit' + $aGrave + '">') -and $f.Contains('<asp:TemplateField HeaderText="Acquista">') -and
        $f.Contains('<asp:CheckBox ID="CheckBox_SelezioneMultipla" runat="server" Text="Seleziona" EnableViewState="false" />'))
}
# S08 i nomi per riga non entrano nel ViewState: i quattro controlli nominati si ricreano a ogni richiesta (rebind in LoadComplete).
function Test-NoViewState([string]$aspx) {
    $f = Flat $aspx
    return ($f.Contains('<asp:LinkButton ID="BT_Rimuovi_wishlist" runat="server" EnableViewState="false" OnClick') -and
        $f.Contains('<asp:TextBox ID="tbQuantita" runat="server" Text="1" CssClass="ks-qty" EnableViewState="false" />') -and
        $f.Contains('<asp:CheckBox ID="CheckBox_SelezioneMultipla" runat="server" Text="Seleziona" EnableViewState="false" />') -and
        $f.Contains('<asp:ImageButton ID="ImageButton1" runat="server" EnableViewState="false" ImageUrl'))
}
# S07 schede sotto 1200 solo per le righe di dati, aree di tocco di 44 px.
function Test-Css([string]$aspx) {
    $css = Flat (Get-Block $aspx '<style id="ksWishlistCardStyles">' '</style>')
    return ($css.Contains('@media (max-width: 1199.98px) {') -and
        $css.Contains($cardSel + ' { display: grid;') -and
        $css.Contains('.ks-myaccount .tf-table-wishlist > thead { position: absolute;') -and
        $css.Contains($cardSel + ' > td.wishlist-item_remove > a { display: inline-flex; align-items: center; justify-content: center; width: 44px; height: 44px; }') -and
        $css.Contains($cardSel + ' > td.wishlist-item_action .ks-btn-image { width: 44px; height: 44px;') -and
        $css.Contains($cardSel + ' > td.wishlist-item_action input[type="checkbox"] + label { display: inline-flex; align-items: center; min-height: 44px;') -and
        -not $css.Contains('> tbody > tr {') -and -not $css.Contains('> tbody > tr > td {'))
}

Check (Test-Thead $vbSrc $aspxSrc) 'S01 intestazioni nel thead'
Check (Test-RowMarker $aspxSrc) 'S02 marcatore delle righe di dati'
Check (Test-Icon $aspxSrc) 'S03 icona della X senza la classe remove'
Check (Test-Names $vbSrc) 'S04 nomi con l articolo, anche sulla riga spenta'
Check (Test-Image $aspxSrc) 'S05 link dell immagine fuori dal tab'
Check (Test-Headers $aspxSrc) 'S06 intestazioni e etichetta della casella'
Check (Test-Css $aspxSrc) 'S07 schede sotto 1200 e aree di tocco'
Check (Test-NoViewState $aspxSrc) 'S08 nomi per riga fuori dal ViewState'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Thead (Mutate $vbSrc 'If Me.GridView1.HeaderRow IsNot Nothing Then Me.GridView1.HeaderRow.TableSection = TableRowSection.TableHeader' 'If Me.GridView1.HeaderRow IsNot Nothing Then Me.GridView1.HeaderRow.TableSection = TableRowSection.TableBody' 'M1') $aspxSrc) 'M1 intestazioni nel corpo'
    Detected (Test-Css (Mutate $aspxSrc ($cardSel + ' { display: grid;') '.ks-myaccount .tf-table-wishlist > tbody > tr { display: grid;' 'M2')) 'M2 schede su ogni riga (pager e intestazione)'
    Detected (Test-Icon (Mutate $aspxSrc "<i class='icon-close' aria-hidden='true'></i>" "<i class='icon-close remove' aria-hidden='true'></i>" 'M3')) 'M3 icona con la classe remove'
    Detected (Test-Names (Mutate $vbSrc 'buy.AlternateText = name & " non disponibile"' 'buy.AlternateText = "Non disponibile"' 'M4')) 'M4 nome generico sulla riga spenta'
    Detected (Test-Names (Mutate $vbSrc 'pick.InputAttributes("aria-label")' 'pick.Attributes("aria-label")' 'M5')) 'M5 nome della casella sullo span'
    Detected (Test-Css (Mutate $aspxSrc 'justify-content: center; width: 44px; height: 44px; }' 'justify-content: center; }' 'M6')) 'M6 X senza area di 44 px'
    Detected (Test-RowMarker (Mutate $aspxSrc '<RowStyle CssClass="ks-wl-row" />' '<RowStyle />' 'M7')) 'M7 righe senza marcatore'
    Detected (Test-NoViewState (Mutate $aspxSrc 'runat="server" EnableViewState="false" ImageUrl' 'runat="server" ImageUrl' 'M8')) 'M8 nome del carrello nel ViewState'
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
    # 20063 acquistabile, 21959/22070 senza pezzi, 18503 in arrivo, 14147 con & e virgolette, 21644 con virgolette, 20020 con 255 caratteri.
    $fixture = @(20063, 21959, 18503, 22070, 14147, 21644, 20020)
    $removeId = 22070; $tickId = 20063
    $existing = @((Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;").Split(',') | Where-Object { $_ -ne '' })
    $toInsert = @($fixture | Where-Object { $existing -notcontains [string]$_ })
    # Righe in coda (id piu alti: la wishlist ordina per id) fino a superare la PageSize dell'azienda (15 sul LAB): pager vero.
    $filler = @((Get-Scalar ("SELECT COALESCE(GROUP_CONCAT(id ORDER BY id), '') AS ksval FROM (SELECT DISTINCT id FROM vsuperarticoli WHERE NListino = $listino AND id > 22070 AND id NOT IN (SELECT id_articolo FROM wishlist WHERE id_utente = $uid) ORDER BY id LIMIT 8) t;")).Split(',') | Where-Object { $_ -ne '' })
    $wlBefore = [int](Get-Scalar "SELECT COALESCE(MAX(id_wishlist),0) AS ksval FROM wishlist;")
    if ($wlBefore -le 0) { throw 'LAB_BASELINE_UNREADABLE' }
    $names = @{}
    $raw = Get-Scalar ("SET SESSION group_concat_max_len = 100000; SELECT GROUP_CONCAT(CONCAT(id, ':', REPLACE(TO_BASE64(d), CHAR(10), '')) SEPARATOR ';') AS ksval FROM (SELECT id, MAX(Descrizione1) AS d FROM vsuperarticoli WHERE NListino = $listino AND id IN (" + ($fixture -join ',') + ") GROUP BY id) t;")
    foreach ($pair in $raw.Split(';')) {
        $kv = $pair.Split(':')
        $names[$kv[0]] = ([regex]::Replace([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($kv[1])), '\s+', ' ')).Trim()
    }
    function Tap($b, [double]$x, [double]$y) {
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mousePressed'; x = $x; y = $y; button = 'left'; clickCount = 1 }
        $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseReleased'; x = $x; y = $y; button = 'left'; clickCount = 1 }
    }
    $layoutJs = @'
(function(){
 var vw=document.documentElement.clientWidth,t=document.getElementById('MainContent_GridView1');
 if(!t)return JSON.stringify({missing:true});
 function r(e){var b=e.getBoundingClientRect();return {l:b.left,r:b.right,t:b.top,b:b.bottom,w:b.width,h:b.height}}
 var all=[].slice.call(t.rows);
 var data=all.filter(function(x){return [].some.call(x.cells,function(c){return c.tagName==='TD'&&c.classList.contains('wishlist-item_stock')})});
 var head=t.tHead?[].slice.call(t.tHead.querySelectorAll('th')).map(function(h){return h.textContent.replace(/\s+/g,' ').trim()}):[];
 var bodyTh=0;[].forEach.call(t.tBodies,function(tb){[].forEach.call(tb.rows,function(x){bodyTh+=[].filter.call(x.cells,function(c){return c.tagName==='TH'}).length})});
 var pager=all.filter(function(x){return data.indexOf(x)<0&&x.parentNode.tagName==='TBODY'});
 var tb=t.getBoundingClientRect(),over=[].slice.call(t.querySelectorAll('tbody *')).filter(function(e){var b=e.getBoundingClientRect();return b.width>0&&e.offsetParent&&(b.right>tb.right+0.5||b.left<tb.left-0.5)}).map(function(e){return e.tagName+'.'+e.className}).slice(0,3);
 var vs=document.getElementById('__VIEWSTATE');
 return JSON.stringify({vw:vw,docW:document.documentElement.scrollWidth,tR:tb.right,over:over,head:head,bodyTh:bodyTh,vs:vs?vs.value.length:0,
  pager:pager.map(function(p){var b=r(p);return {cls:p.className,disp:getComputedStyle(p).display,l:b.l,r:b.r,h:b.h,links:p.querySelectorAll('a').length}}),
  rows:data.map(function(x){
   var box=r(x),a=x.querySelector('td.wishlist-item_info a'),id=a?(a.getAttribute('href').match(/id=(\d+)/)||[])[1]:'';
   var rm=x.querySelector('td.wishlist-item_remove > a'),buy=x.querySelector('input[type=image]'),q=x.querySelector('input.ks-qty'),cb=x.querySelector('input[type=checkbox]'),
       lb=cb?x.querySelector('label[for="'+cb.id+'"]'):null,il=x.querySelector('td.wishlist-item_image a'),img=il?il.querySelector('img'):null,icon=rm?rm.querySelector('i'):null;
   var parts=[].slice.call(x.querySelectorAll('td > a, td input, td label, td img, .ks-availability, .price-wrap, .ks-wl-unavailable')).filter(function(e){return e.offsetParent&&e.getBoundingClientRect().width>0});
   var out=parts.filter(function(e){var b=e.getBoundingClientRect();return b.left<-0.5||b.right>vw+0.5||b.left<box.l-0.5||b.right>box.r+0.5||b.top<box.t-0.5||b.bottom>box.b+0.5}).map(function(e){return e.tagName+'.'+e.className}).slice(0,3);
   return {id:id,cls:x.className,disp:getComputedStyle(x).display,h:Math.round(box.h),out:out,
    rm:rm?{w:r(rm).w,h:r(rm).h,label:rm.getAttribute('aria-label')||'',icon:icon?icon.className:''}:null,
    buy:buy?{w:r(buy).w,h:r(buy).h,alt:buy.getAttribute('alt')||'',off:buy.disabled}:null,
    qty:q?(q.getAttribute('aria-label')||''):null,
    cb:cb?{label:cb.getAttribute('aria-label')||'',text:lb?lb.textContent.trim():'',lw:lb?r(lb).w:0,lh:lb?r(lb).h:0}:null,
    img:il?{hidden:il.getAttribute('aria-hidden')||'',tab:il.getAttribute('tabindex')||'',alt:img?img.getAttribute('alt'):null}:null}
  })});
})()
'@
    $restored = $false
    $seenPager = $false
    try {
        $all = @($toInsert) + @($filler)
        if ($all.Count -gt 0) { $null = Invoke-Sql ("INSERT INTO wishlist (id_utente, id_articolo) VALUES " + (($all | ForEach-Object { "($uid, $_)" }) -join ', ') + ";") -Write }
        foreach ($w in $Widths) {
            $phone = ($w -lt 1200)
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
                $m = ([string](Invoke-KsJs $b $layoutJs)) | ConvertFrom-Json
                $rows = @($m.rows | ForEach-Object { $_ })
                $pager = @($m.pager | ForEach-Object { $_ })
                $vw = [double]$m.vw
                Write-Host ('  W' + $w + ' vw ' + $vw + ' righe ' + $rows.Count + ' altezze ' + (@($rows | ForEach-Object { $_.h }) -join ' ') + ' ViewState ' + $m.vs)
                Check ($rows.Count -ge 15) ('L01 ' + $w + ': prima pagina piena (' + $rows.Count + ' righe)')
                $expHead = @('', '', 'Prodotto', 'Prezzo', ('Disponibilit' + $aGrave), 'Acquista')
                Check ((@($m.head) -join '|') -eq ($expHead -join '|') -and [int]$m.bodyTh -eq 0) ('L02 ' + $w + ': intestazioni nel thead (' + (@($m.head) -join '|') + ', th nel corpo ' + $m.bodyTh + ')')
                Check (@($rows | Where-Object { (' ' + $_.cls + ' ') -notmatch ' ks-wl-row ' }).Count -eq 0) ('L03 ' + $w + ': ogni riga di dati con ks-wl-row')
                if ($pager.Count -gt 0) { $seenPager = $true }
                Check ($pager.Count -eq 1 -and $pager[0].cls -notmatch 'ks-wl-row' -and $pager[0].disp -ne 'grid' -and [double]$pager[0].r -le $vw + 0.5 -and [int]$pager[0].links -ge 1) ('L04 ' + $w + ': pager in basso, non scheda, dentro lo schermo')
                Check ([double]$m.docW -le $vw + 0.5 -and [double]$m.tR -le $vw + 0.5 -and @($m.over).Count -eq 0) ('L05 ' + $w + ': nessuno scorrimento orizzontale (pagina ' + $m.docW + '/' + $vw + ', tabella fino a ' + $m.tR + ', fuori dalla tabella ' + (@($m.over) -join ',') + ')')
                $outRows = @($rows | Where-Object { @($_.out).Count -gt 0 })
                Check ($outRows.Count -eq 0) ('L06 ' + $w + ': ogni controllo dentro lo schermo e dentro la sua riga (' + (@($outRows | ForEach-Object { $_.id + ':' + (@($_.out) -join ',') }) -join ' ') + ')')
                if ($phone) {
                    Check (@($rows | Where-Object { $_.disp -ne 'grid' }).Count -eq 0) ('L07 ' + $w + ': righe di dati come schede')
                    $small = @($rows | Where-Object { $null -eq $_.rm -or $_.rm.w -lt 44 -or $_.rm.h -lt 44 -or $null -eq $_.buy -or $_.buy.w -lt 44 -or $_.buy.h -lt 44 -or $null -eq $_.cb -or $_.cb.lh -lt 44 -or $_.cb.lw -lt 44 })
                    Check ($small.Count -eq 0) ('L08 ' + $w + ': X, carrello ed etichetta della casella almeno 44x44 (' + (@($small | Select-Object -First 1 | ForEach-Object { $_.id + ' ' + ($_ | ConvertTo-Json -Compress -Depth 3) }) -join '') + ')')
                } else {
                    Check (@($rows | Where-Object { $_.disp -ne 'table-row' }).Count -eq 0) ('L07 ' + $w + ': righe di tabella sul computer')
                }
                if ($w -eq 390) {
                    foreach ($k in $fixture) {
                        $row = @($rows | Where-Object { $_.id -eq [string]$k })
                        $n = $names[[string]$k]
                        $ok = ($row.Count -eq 1 -and $null -ne $n -and $row[0].rm.label -eq ('Rimuovi ' + $n + ' dalla wishlist') -and $row[0].qty -eq ('Quantit' + $aGrave + ' di ' + $n) -and
                            $row[0].cb.label -eq ('Seleziona ' + $n) -and $row[0].cb.text -eq 'Seleziona' -and $row[0].rm.icon -notmatch '(^| )remove( |$)' -and
                            $row[0].img.hidden -eq 'true' -and $row[0].img.tab -eq '-1' -and $row[0].img.alt -eq '')
                        if ($ok) { $ok = (($row[0].buy.off -and $row[0].buy.alt -eq ($n + ' non disponibile')) -or (-not $row[0].buy.off -and $row[0].buy.alt -eq ('Aggiungi ' + $n + ' al carrello'))) }
                        Check $ok ('L09 ' + $k + ': nomi con l articolo (' + $(if ($row.Count -eq 1) { $row[0].rm.label + ' | ' + $row[0].buy.alt } else { 'riga assente' }) + ')')
                    }
                    # Tocco vero sull'etichetta della casella: la spunta.
                    $tick = [string](Invoke-KsJs $b ("(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=$tickId""]');var x=a.closest('tr'),cb=x.querySelector('input[type=checkbox]'),lb=cb?x.querySelector('label[for=""'+cb.id+'""]'):null;if(!lb)return 'NOLABEL';lb.scrollIntoView({block:'center',behavior:'instant'});return 'OK'})()"))
                    Start-Sleep -Milliseconds 500
                    if ($tick -ne 'NOLABEL') { $tick = [string](Invoke-KsJs $b ("(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=$tickId""]');var x=a.closest('tr'),cb=x.querySelector('input[type=checkbox]'),lb=x.querySelector('label[for=""'+cb.id+'""]');var b=lb.getBoundingClientRect();return (b.left+b.width-6)+'|'+(b.top+b.height/2)})()")) }
                    if ($tick -ne 'NOLABEL') { $p = $tick.Split('|'); Tap $b ([double]$p[0]) ([double]$p[1]); Start-Sleep -Milliseconds 400 }
                    $checked = [string](Invoke-KsJs $b ("(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=$tickId""]');return String(a.closest('tr').querySelector('input[type=checkbox]').checked)})()"))
                    Check ($checked -eq 'true') ('L10 tocco sull etichetta: casella spuntata (' + $tick + ' ' + $checked + ')')
                    # Tocco vero sull'icona della X: la riga va tolta davvero (database e pagina ricaricata).
                    $pos = [string](Invoke-KsJs $b ("(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=$removeId""]');var rm=a.closest('tr').querySelector('td.wishlist-item_remove > a');rm.scrollIntoView({block:'center',behavior:'instant'});return 'OK'})()"))
                    Start-Sleep -Milliseconds 500
                    $pos = [string](Invoke-KsJs $b ("(function(){var a=document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=$removeId""]');var rm=a.closest('tr').querySelector('td.wishlist-item_remove > a');var b=rm.getBoundingClientRect(),x=b.left+b.width/2,y=b.top+b.height/2,hit=document.elementFromPoint(x,y);return x+'|'+y+'|'+(hit&&hit.closest('a')===rm?'IN':'OUT')+'|'+(hit?hit.tagName:'')})()"))
                    $p = $pos.Split('|')
                    Tap $b ([double]$p[0]) ([double]$p[1])
                    Start-Sleep -Seconds 4
                    try { Wait-KsLoad $b 60 } catch { }
                    $dbLeft = Get-Scalar "SELECT COUNT(*) AS ksval FROM wishlist WHERE id_utente = $uid AND id_articolo = $removeId;"
                    Open-KsUrl $b ($base + '/wishlist.aspx') 300 | Out-Null; Start-Sleep -Seconds 1
                    $still = [string](Invoke-KsJs $b ("String(!!document.querySelector('#MainContent_GridView1 td.wishlist-item_info a[href*=""id=$removeId""]'))"))
                    Check ($p[2] -eq 'IN' -and $p[3] -eq 'I' -and $dbLeft -eq '0' -and $still -eq 'false') ('L11 tocco sull icona della X: articolo tolto (' + $pos + ', db ' + $dbLeft + ', pagina ' + $still + ')')
                }
            } finally { Stop-KsBrowser $b }
        }
        Check $seenPager 'L12 pager presente con piu righe della PageSize'
    } finally {
        $null = Invoke-Sql ("DELETE FROM wishlist WHERE id_wishlist > $wlBefore AND id_utente = $uid AND @@server_uuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10';") -Write
        $after = @((Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;").Split(',') | Where-Object { $_ -ne '' })
        # Se la riga tolta col tocco era preesistente (non inserita dal test) la si rimette.
        foreach ($x in $existing) { if ($after -notcontains $x) { $null = Invoke-Sql ("INSERT INTO wishlist (id_utente, id_articolo) VALUES ($uid, $x);") -Write } }
        $final = (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(id_articolo ORDER BY id_articolo), '') AS ksval FROM wishlist WHERE id_utente = $uid;")
        $restored = ($final -eq ($existing -join ','))
        Close-LabSite
    }
    Check $restored 'L13 ripristino: wishlist di PROVA come prima'
    foreach ($e in $e2e) { $failures.Add($e) }
}

Write-Host ('Test-WishlistMobileCards: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
