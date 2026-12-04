# REFURB-BADGE-IMAGE-1A: il bollino "Ricondizionato" usa l'immagine Public/assets/images/img/refurbished.png
# in catalogo (ProductCard e riserva di articoli.aspx), HOME e pagina prodotto.
# Senza parametri: controlli sul sorgente e mutanti. Con -Lab: prova nel browser sul LAB (https://www.taikun.it:18843).
# -RequireHome: la HOME deve mostrare almeno un bollino (fixture LAB preparata a parte), altrimenti NON ESEGUITO.
param([switch]$Lab, [switch]$RequireHome, [string]$BaseUrl = 'https://www.taikun.it:18843')

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = Split-Path -Parent $PSScriptRoot
$Version = '20261203'
$ImagePath = '/Public/assets/images/img/refurbished.png'
$failures = New-Object System.Collections.Generic.List[string]

function Read-Text([string]$rel) { [IO.File]::ReadAllText((Join-Path $root $rel)) }

$files = [ordered]@{
    card     = 'Public/ui/controls/ProductCard.ascx'
    catalog  = 'articoli.aspx'
    css      = 'Public/assets/keepstore/css/catalog-ui.css'
    home     = 'Default.aspx.vb'
    pdp      = 'articolo.aspx'
    pdpcss   = 'Public/assets/keepstore/css/product-ui.css'
}

function Get-SourceProblems($t) {
    $p = New-Object System.Collections.Generic.List[string]
    $imgV = [regex]::Escape($ImagePath + '?v=' + $Version)
    $badge = '<div class="ks-refurb-badge"><img src="' + $ImagePath + '?v=' + $Version + '" alt="'
    # S1 card: immagine nel riquadro, dopo la promo, niente testo nel cerchio rosso
    if ($t.card -notmatch [regex]::Escape($badge)) { $p.Add('S1 ProductCard senza il bollino immagine') }
    if ($t.card -match 'ks-badge-refurb"') { $p.Add('S1 ProductCard ha ancora il bollino testuale') }
    $iPromo = $t.card.IndexOf('phBadge'); $iRef = $t.card.IndexOf('ks-refurb-badge')
    if ($iPromo -lt 0 -or $iRef -lt $iPromo) { $p.Add('S1 ProductCard: bollino non dopo la promo') }
    # S2 riserva di articoli.aspx: stesso markup, dopo la promo
    if ($t.catalog -notmatch [regex]::Escape($badge)) { $p.Add('S2 articoli.aspx senza il bollino immagine') }
    if ($t.catalog -match 'ks-badge-refurb"') { $p.Add('S2 articoli.aspx ha ancora il bollino testuale') }
    $iP = $t.catalog.IndexOf('CatalogPromoBadgeHtml(Container.DataItem)'); $iR = $t.catalog.IndexOf('ID="phRefurbBadge"')
    if ($iP -lt 0 -or $iR -lt $iP) { $p.Add('S2 articoli.aspx: riserva non dopo la promo') }
    # S3 CSS del catalogo
    $sel = '#ksCatalogPage article.card-product .card-product-wrapper > .ks-refurb-badge'
    $blk = [regex]::Match($t.css, [regex]::Escape($sel) + '\s*\{([^}]*)\}')
    if (-not $blk.Success) { $p.Add('S3 regola del bollino mancante o senza #ksCatalogPage') }
    else {
        $b = $blk.Groups[1].Value
        if ($b -notmatch 'z-index:\s*[3-9]') { $p.Add('S3 z-index del bollino mancante') }
        if ($b -notmatch 'pointer-events:\s*none') { $p.Add('S3 pointer-events del bollino mancante') }
        if ($b -notmatch 'position:\s*absolute') { $p.Add('S3 posizione del bollino mancante') }
    }
    if ($t.css -notmatch [regex]::Escape($sel + ' img') + '\s*\{[^}]*object-fit:\s*contain') { $p.Add('S3 immagine senza object-fit contain') }
    if ($t.css -notmatch [regex]::Escape('#ksCatalogPage article.card-product .card-product-wrapper > .box-sale-wrap ~ .ks-refurb-badge') + '\s*\{[^}]*top:') { $p.Add('S3 bollino sotto la promo mancante') }
    if ($t.css -notmatch [regex]::Escape('#ksCatalogPage article.card-product .card-product-wrapper > .box-sale-wrap') + '\s*\{[^}]*z-index:\s*[3-9]') { $p.Add('S3 promo senza z-index (sparisce in hover)') }
    # S4 cache-buster sugli URL mostrati
    if ($t.home -notmatch $imgV) { $p.Add('S4 Default.aspx.vb senza ?v') }
    if ($t.pdp -notmatch ([regex]::Escape('<img src="' + $ImagePath + '?v=' + $Version + '" alt=""'))) { $p.Add('S4 articolo.aspx senza ?v o alt non vuoto') }
    # S5 versioni dei CSS e dimensione nella pagina prodotto
    if ($t.catalog -notmatch 'css/catalog-ui\.css"\) %>\?v=(?:20261203-refurb-badge-1a|20261204-catalog-list-ux-2[abc])') { $p.Add('S5 versione catalog-ui.css non aggiornata') }
    if ($t.pdp -notmatch 'css/product-ui\.css"\) %>\?v=(?:20261203-refurb-badge-1a|20261204-pdp-ux-2a|20261204-pdp-ux-2b|20261204-pdp-ux-2c)') { $p.Add('S5 versione product-ui.css non aggiornata') }
    if ($t.pdpcss -notmatch '\.ks-refurbished-detail img\s*\{[^}]*height:\s*40px[^}]*width:\s*40px') { $p.Add('S5 immagine della pagina prodotto non 40 px') }
    return ,$p
}

$texts = @{}
foreach ($k in $files.Keys) { $texts[$k] = Read-Text $files[$k] }
foreach ($x in (Get-SourceProblems $texts)) { $failures.Add($x) }

# Mutanti: ognuno deve essere scoperto dai controlli sul sorgente
$mutants = [ordered]@{
    'MT1 senza z-index'          = @{ css = { param($s) [regex]::Replace($s, '(\.ks-refurb-badge\s*\{[^}]*?)z-index:\s*3;', '$1') } }
    'MT2 senza pointer-events'   = @{ css = { param($s) $s.Replace('pointer-events: none;', '') } }
    'MT3 senza #ksCatalogPage'   = @{ css = { param($s) $s.Replace('#ksCatalogPage article.card-product .card-product-wrapper > .ks-refurb-badge {', 'article.card-product .card-product-wrapper > .ks-refurb-badge {') } }
    'MT4 riserva prima promo'    = @{ catalog = { param($s) $i = $s.IndexOf('<%# CatalogPromoBadgeHtml(Container.DataItem) %>'); $j = $s.IndexOf('<asp:PlaceHolder ID="phRefurbBadge"'); if ($i -lt 0 -or $j -lt 0) { return $s }; $s.Remove($i, '<%# CatalogPromoBadgeHtml(Container.DataItem) %>'.Length).Insert($j, '<%# CatalogPromoBadgeHtml(Container.DataItem) %>') } }
    'MT5 ?v mancante in HOME'    = @{ home = { param($s) $s.Replace('refurbished.png?v=' + $Version, 'refurbished.png') } }
    'MT6 card col vecchio testo' = @{ card = { param($s) [regex]::Replace($s, '<div class="ks-refurb-badge">.*?</div>', '<div class="box-sale-wrap pst-default"><p class="small-text ks-badge-refurb"><%= SafeRefurbishedText %></p></div>') } }
}
foreach ($name in $mutants.Keys) {
    $m = @{}; foreach ($k in $texts.Keys) { $m[$k] = $texts[$k] }
    foreach ($k in $mutants[$name].Keys) { $m[$k] = & $mutants[$name][$k] $m[$k] }
    $changed = $false; foreach ($k in $texts.Keys) { if ($m[$k] -ne $texts[$k]) { $changed = $true } }
    if (-not $changed) { $failures.Add("$name non applicabile (testo non trovato)"); continue }
    if ((Get-SourceProblems $m).Count -eq 0) { $failures.Add("$name NON scoperto") } else { "  mutante scoperto: $name" }
}

if ($failures.Count -gt 0) { $failures | ForEach-Object { "  FAIL $_" }; "REFURB_BADGE_SOURCE FAIL ($($failures.Count))"; if (-not $Lab) { exit 1 } }
else { "REFURB_BADGE_SOURCE PASS" }
if (-not $Lab) { exit 0 }

# ---------- prova LAB nel browser ----------
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$fileHash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $root 'Public/assets/images/img/refurbished.png')).Hash.ToLowerInvariant()
$labFail = New-Object System.Collections.Generic.List[string]
function Ok([bool]$cond, [string]$id, [string]$msg) { if ($cond) { "  ok   $id $msg" } else { "  FAIL $id $msg"; $script:labFail.Add($id) } }

$probe = @'
(async function(sel){
  async function hash(u){var r=await fetch(u,{cache:'no-store'});var b=await r.arrayBuffer();var d=await crypto.subtle.digest('SHA-256',b);return Array.from(new Uint8Array(d)).map(function(x){return x.toString(16).padStart(2,'0')}).join('');}
  var out=[];var list=document.querySelectorAll(sel);
  for(var i=0;i<list.length;i++){var e=list[i];var img=e.tagName==='IMG'?e:e.querySelector('img');var r=e.getBoundingClientRect();
    var w=e.closest('.card-product-wrapper');var promo=w?w.querySelector(':scope > .box-sale-wrap'):null;var pr=promo?promo.getBoundingClientRect():null;var wr=w?w.getBoundingClientRect():null;
    var inter=pr?!(r.right<=pr.left||pr.right<=r.left||r.bottom<=pr.top||pr.bottom<=r.top):false;
    var inside=wr?(r.left>=wr.left-0.5&&r.right<=wr.right+0.5&&r.top>=wr.top-0.5&&r.bottom<=wr.bottom+0.5):true;
    var hit=null;if(w){document.documentElement.style.scrollBehavior='auto';e.scrollIntoView({block:'center',behavior:'instant'});await new Promise(function(z){setTimeout(z,50)});r=e.getBoundingClientRect();var el=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);hit=el?(el.closest('a.product-img')?'link':(el.className||el.tagName)):'none';}
    out.push({w:Math.round(r.width),h:Math.round(r.height),src:img?img.getAttribute('src'):'',alt:img?img.getAttribute('alt'):null,ok:img?(img.complete&&img.naturalWidth):0,
      hash:img?await hash(img.currentSrc||img.src):'',promo:!!promo,inter:inter,inside:inside,z:getComputedStyle(e).zIndex,hit:hit});}
  return JSON.stringify(out);})
'@

function Get-Badges($b, [string]$sel) {
    $raw = [string](Invoke-KsJs $b ($probe + "('" + $sel + "')"))
    if ([string]::IsNullOrEmpty($raw)) { return @() }
    return @(ConvertFrom-Json $raw)
}

$viewports = @(1280, 390, 360)
$layouts = @('tabgrid-1', 'tabgrid-2', 'tablist-1', 'tablist-2')
foreach ($vw in $viewports) {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $vw -Height 900
    try {
        $want = if ($vw -lt 576) { 38 } else { 44 }
        foreach ($lay in $layouts) {
            Open-KsUrl $b "$BaseUrl/articoli.aspx?ricondizionato=1" | Out-Null
            $null = Invoke-KsJs $b ("sessionStorage.setItem('KeepStore:CatalogLayout','" + $lay + "');location.reload();1")
            Start-Sleep -Seconds 4
            $grid = [string](Invoke-KsJs $b "(document.querySelector('#gridLayout')||{className:''}).className")
            $bs = Get-Badges $b '#ksCatalogPage article.card-product .ks-refurb-badge'
            $id = "C_${vw}_$lay"
            $withPromo = @($bs | Where-Object { $_.promo }).Count; $noPromo = @($bs | Where-Object { -not $_.promo }).Count
            if ($withPromo -lt 1 -or $noPromo -lt 1) { Ok $false $id "NON ESEGUITO: card con promo=$withPromo senza=$noPromo"; continue }
            Ok ($grid -match ('layout-' + $lay)) $id "layout applicato ($grid)"
            $bad = @($bs | Where-Object { $_.src -ne ($ImagePath + '?v=' + $Version) -or $_.ok -ne 128 -or $_.hash -ne $fileHash -or [math]::Abs($_.w - $want) -gt 1 -or [math]::Abs($_.h - $want) -gt 1 -or $_.inter -or -not $_.inside -or [int]$_.z -le 1 -or $_.hit -ne 'link' -or $_.alt -ne 'Ricondizionato' })
            $detail = if ($bad.Count) { ($bad | Select-Object -First 1 | ConvertTo-Json -Compress) } else { '' }
            Ok ($bad.Count -eq 0) $id ("$($bs.Count) bollini (promo $withPromo), $want px, immagine nuova, dentro la card, senza sovrapposizione, sopra la foto, tocco sul link $detail")
            $txt = [int](Invoke-KsJs $b "document.querySelectorAll('.ks-badge-refurb').length")
            Ok ($txt -eq 0) "${id}_testo" 'nessun bollino testuale'
        }
    } finally { Stop-KsBrowser $b }
}

$b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
try {
    # ricerca: stesso numero di bollini di prima (1 su "benq")
    Open-KsUrl $b "$BaseUrl/articoli.aspx?q=benq" | Out-Null; Start-Sleep -Seconds 2
    $n = [int](Invoke-KsJs $b "document.querySelectorAll('#ksCatalogPage article.card-product .ks-refurb-badge').length")
    $cards = [int](Invoke-KsJs $b "document.querySelectorAll('#ksCatalogPage article.card-product').length")
    Ok ($n -eq 1 -and $cards -gt 1) 'R1_benq' "bollini $n su $cards card (prima 1): i prodotti nuovi non hanno il bollino"
    # pagina prodotto
    Open-KsUrl $b "$BaseUrl/articolo.aspx?id=16483&TCid=-1" | Out-Null; Start-Sleep -Seconds 2
    $p = Get-Badges $b '.ks-refurbished-detail img'
    Ok ($p.Count -eq 1 -and $p[0].src -eq ($ImagePath + '?v=' + $Version) -and $p[0].hash -eq $fileHash -and $p[0].w -eq 40 -and $p[0].alt -eq '') 'P1_prodotto' ("immagine nuova 40 px, alt vuoto " + ($p | ConvertTo-Json -Compress))
    $span = [int](Invoke-KsJs $b "document.querySelectorAll('.ks-badge-refurb-main').length")
    Ok ($span -eq 0) 'P2_prodotto' 'nessuno span testuale aggiunto dallo script'
    # HOME
    Open-KsUrl $b "$BaseUrl/Default.aspx" | Out-Null; Start-Sleep -Seconds 3
    $h = Get-Badges $b '.ks-home-corner-badge-stack .badge-refurbished img'
    if ($h.Count -eq 0) { Ok (-not $RequireHome) 'H1_home' 'NON ESEGUITO: nessun ricondizionato in HOME (fixture assente)' }
    else {
        $badH = @($h | Where-Object { $_.src -ne ($ImagePath + '?v=' + $Version) -or $_.hash -ne $fileHash -or $_.ok -ne 128 })
        Ok ($badH.Count -eq 0) 'H1_home' "$($h.Count) bollini in HOME con l'immagine nuova"
    }
} finally { Stop-KsBrowser $b }

if ($labFail.Count -gt 0 -or $failures.Count -gt 0) { "REFURB_BADGE_LAB FAIL ($($labFail.Count))"; exit 1 }
"REFURB_BADGE_LAB PASS"
