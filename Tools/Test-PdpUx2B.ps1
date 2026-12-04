[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320/360/390/430, tablet 768, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Prodotto non disponibile (4 strumenti, con la richiesta di avviso) e prodotto disponibile (3 strumenti).
    [int]$UnavailableProductId = 17189,
    [int]$AvailableProductId = 21906
)

# PDP-UX-2B - scheda prodotto, parte alta sul telefono (04/12/2026).
# Strumenti (informazioni, avvisami, condividi, stampa) in riquadri uguali e compatti: avvisami primo e a tutta riga,
# gli altri in riga (tre da 360 px, due piu uno a 320), etichette intere; meno bianco sopra la foto e prima delle
# sezioni; a tutte le larghezze niente filetto orfano nella riga Codice / EAN / Marca e furgone allineato alla disponibilita.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
$script:failures = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { Write-Output ('PASS ' + $code) } else { Write-Output ('FAIL ' + $code); $script:failures++ }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $out = $text.Replace(($old -replace "`r`n", "`n"), ($new -replace "`r`n", "`n"))
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $a = $text.IndexOf($start); if ($a -lt 0) { return '' }
    if ($end -eq '') { return $text.Substring($a) }
    $b = $text.IndexOf($end, $a + $start.Length); if ($b -lt 0) { return '' }
    return $text.Substring($a, $b - $a)
}

# S01 markup: avvisami prima di informazioni negli strumenti; classe della riga del furgone; versione del foglio.
function Test-Markup([string]$aspx) {
    $nav = Get-Block $aspx '<nav class="ks-pdp-tools"' '</nav>'
    $notify = $nav.IndexOf('<asp:PlaceHolder ID="phToolNotify"')
    $info = $nav.IndexOf('<asp:HyperLink ID="lnkToolInfo"')
    return ($nav -ne '' -and $notify -ge 0 -and $info -gt $notify -and
            $aspx -match '(?s)<p class="ks-pdp-availability-line">\s*<i class="icon-delivery-2" aria-hidden="true"></i>\s*<asp:Literal ID="litBuyBoxAvailability" runat="server" />\s*</p>' -and
            $aspx -match 'css/product-ui\.css"\) %>\?v=20261204-pdp-ux-2[bc]"')
}
# S02 stile: regole del blocco KS-A04-PDP-UX-2B.
function Test-Style([string]$css) {
    $m = Get-Block $css '/* KS-A04-PDP-UX-2B' ''
    $phone = Get-Block $m '@media screen and (max-width: 767.98px) {' ''
    return ($m -ne '' -and $phone -ne '' -and
            $m.Contains(".ks-product-page .product-info-rate-wrap > li {`n  padding-right: 0;`n}") -and
            $m.Contains(".ks-product-page .product-info-rate-wrap > li::after {`n  content: none;`n}") -and
            $m.Contains(".ks-product-page .ks-pdp-availability-line {`n  display: flex;`n  align-items: flex-start;`n  gap: 8px;") -and
            $m.Contains(".ks-product-page .ks-pdp-availability-line > .icon-delivery-2 {`n  flex: 0 0 auto;`n  margin-top: 7px;") -and
            $m.Contains(".ks-product-page .ks-pdp-availability-line > .ks-availability {`n  margin-top: 0;") -and
            $m -match '(?s)@media screen \{\s*\.ks-product-page \.product-info-rate-wrap \{\s*gap: 4px 16px;\s*\}\s*\.ks-product-page \.product-info-rate-wrap > \.star-review \{\s*flex-basis: 100%;' -and
            $phone.Contains(".ks-product-page > section.tf-sp-2 {`n    padding-top: 16px;`n    padding-bottom: 0;") -and
            $phone.Contains(".ks-product-page > section.ks-pdp-sections {`n    padding-top: 24px;") -and
            $phone.Contains(".ks-pdp-tools {`n    display: flex;`n    flex-wrap: wrap;`n    gap: 8px;`n    margin-top: 0;`n    padding-top: 0;`n    border-top: 0;") -and
            $phone.Contains(".ks-pdp-tools > .ks-pdp-tool,`n  .ks-pdp-tools > .ks-pdp-share {`n    flex: 1 1 88px;") -and
            $phone.Contains(".ks-pdp-tools > .ks-pdp-tool--notify,`n  .ks-pdp-tools > .ks-pdp-share[open] {`n    flex-basis: 100%;") -and
            $phone.Contains("min-height: 64px;") -and
            $m -notmatch 'grid-auto-rows|overflow-wrap: anywhere|word-break' -and
            $m -notmatch '@media \(max-width: 767\.98px\)')
}

$aspx = Read-Repo 'articolo.aspx'
$css = Read-Repo 'Public/assets/keepstore/css/product-ui.css'
Check (Test-Markup $aspx) 'S01 avvisami primo negli strumenti, riga del furgone, versione del foglio'
Check (Test-Style $css) 'S02 stile della parte alta (strumenti, spazi, separatori, furgone)'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    $nav = Get-Block $aspx '<nav class="ks-pdp-tools"' '</nav>'
    $infoLine = Get-Block $nav '<asp:HyperLink ID="lnkToolInfo"' '<asp:PlaceHolder ID="phToolShare"'
    $swapped = $nav.Replace($infoLine, '').Replace('<asp:PlaceHolder ID="phToolNotify"', $infoLine + '<asp:PlaceHolder ID="phToolNotify"')
    Detected (Test-Markup ($aspx.Replace($nav, $swapped))) 'M01 avvisami di nuovo dopo informazioni'
    Detected (Test-Style (Mutate $css "    gap: 8px;`n    margin-top: 0;`n    padding-top: 0;`n    border-top: 0;" "    gap: 8px;`n    grid-auto-rows: 1fr;`n    margin-top: 0;`n    padding-top: 0;`n    border-top: 0;" 'M02')) 'M02 righe uguali (grid-auto-rows 1fr)'
    Detected (Test-Style (Mutate $css "flex: 1 1 88px;" "flex: 1 1 96px;" 'M03')) 'M03 base 96 px (due piu uno a 360 px)'
    Detected (Test-Style (Mutate $css "    min-height: 64px;" "    min-height: 64px;`n    overflow-wrap: anywhere;" 'M04')) 'M04 parole spezzate a meta'
    Detected (Test-Style (Mutate $css ".ks-product-page .product-info-rate-wrap > li::after {`n  content: none;" ".ks-product-page .product-info-rate-wrap > li::after {`n  content: `"`";" 'M05')) 'M05 filetto del tema ripristinato'
    Detected (Test-Style (Mutate $css ".ks-pdp-availability-line > .ks-availability {`n  margin-top: 0;" ".ks-pdp-availability-line > .ks-availability {`n  margin-top: 7px;" 'M06')) 'M06 margine della pillola ripristinato'
    Detected (Test-Style (Mutate $css "@media screen and (max-width: 767.98px) {`n  .ks-product-page > section.tf-sp-2" "@media (max-width: 767.98px) {`n  .ks-product-page > section.tf-sp-2" 'M07')) 'M07 regole del telefono anche in stampa'
    Detected (Test-Markup (Mutate $aspx 'css/product-ui.css") %>?v=20261204-pdp-ux-2c"' 'css/product-ui.css") %>?v=20261204-pdp-ux-2a"' 'M08')) 'M08 versione del foglio invariata'
    Detected (Test-Markup (Mutate $aspx '<p class="ks-pdp-availability-line">' '<p>' 'M09')) 'M09 riga del furgone senza classe'
    Detected (Test-Style (Mutate $css "    padding-top: 16px;`n    padding-bottom: 0;" "    padding-top: 16px;`n    padding-bottom: 50px;" 'M10')) 'M10 bianco prima delle sezioni ripristinato'
    Detected (Test-Style (Mutate $css ".ks-pdp-tools > .ks-pdp-tool--notify,`n  .ks-pdp-tools > .ks-pdp-share[open] {`n    flex-basis: 100%;" ".ks-pdp-tools > .ks-pdp-share[open] {`n    flex-basis: 100%;" 'M11')) 'M11 avvisami non a tutta riga'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 var res={bad:[]}; var sy=scrollY;
 function R(e){var r=e.getBoundingClientRect();return {l:r.left,t:r.top+sy,r:r.right,b:r.bottom+sy,w:r.width,h:r.height};}
 var nav=document.querySelector('.ks-product-page .ks-pdp-tools'); if(!nav){return JSON.stringify({bad:['notools']});}
 res.toolsDisplay=getComputedStyle(nav).display;
 var items=[].slice.call(nav.children).filter(function(e){return e.getBoundingClientRect().height>0;});
 var rows=[], prevTop=null, kinds='';
 items.forEach(function(e){
  var t=e.matches('details')?e.querySelector('summary'):e;
  var k=t.classList.contains('ks-pdp-tool--notify')?'n':(e.matches('details')?'s':(t.matches('[data-ks-pdp-print]')?'p':'i'));
  var r=R(e), tr=R(t);
  if(prevTop!==null&&Math.abs(r.t-prevTop)>2){kinds+='|';rows.push([]);} if(prevTop===null)rows.push([]);
  prevTop=r.t; kinds+=k; rows[rows.length-1].push({k:k,h:tr.h,w:tr.w});
  if(tr.w<44||tr.h<44) res.bad.push(k+':small'+Math.round(tr.w)+'x'+Math.round(tr.h));
  if(t.scrollWidth>t.clientWidth+1||t.scrollHeight>t.clientHeight+1) res.bad.push(k+':clipped');
  if(r.l<R(nav).l-0.5||r.r>R(nav).r+0.5) res.bad.push(k+':outside');
  [].slice.call(t.querySelectorAll('.ks-pdp-tool__label,.ks-pdp-tool__hint')).forEach(function(s){
   var tn=s.firstChild; if(!tn||tn.nodeType!==3) return; var txt=tn.nodeValue, re=/\S+/g, m;
   while((m=re.exec(txt))){var rg=document.createRange(); rg.setStart(tn,m.index); rg.setEnd(tn,m.index+m[0].length); if(rg.getClientRects().length!==1) res.bad.push(k+':split:'+m[0]);}
  });
 });
 if(innerWidth<768) rows.forEach(function(row,i){var hs=row.map(function(x){return x.h;}); if(Math.max.apply(null,hs)-Math.min.apply(null,hs)>1) res.bad.push('row'+i+':uneven');});
 res.kinds=kinds;
 res.toolsHeight=items.length?Math.round(R(items[items.length-1]).b-R(items[0]).t):0;
 res.navHeight=Math.round(R(nav).h);
 var info=document.querySelector('.ks-product-page .tf-product-info-list'), media=document.querySelector('.ks-product-page .tf-product-media-wrap');
 var toc=document.querySelector('.ks-product-page [data-ks-pdp-toc]');
 var topEnd=Math.max(R(info).b,R(media).b);
 res.gapBeforeSections=toc?Math.round(R(toc).t-topEnd):null;
 var crumb=document.querySelector('.ks-pdp-breadcrumb'); res.gapAbovePhoto=crumb?Math.round(R(media).t-R(crumb).b):null;
 var sp=getComputedStyle(document.querySelector('.ks-product-page > section.tf-sp-2')), ss=getComputedStyle(document.querySelector('.ks-product-page > section.ks-pdp-sections'));
 res.pads=sp.paddingTop+'/'+sp.paddingBottom+'/'+ss.paddingTop;
 var lis=[].slice.call(document.querySelectorAll('.ks-product-page .product-info-rate-wrap > li')).filter(function(e){return e.getBoundingClientRect().height>0;});
 lis.forEach(function(li,i){var a=getComputedStyle(li,'::after'); if(a.content!=='none'&&a.content!=='normal') res.bad.push('sep'+i+':'+a.content);});
 var star=document.querySelector('.ks-product-page .product-info-rate-wrap > .star-review'), ul=star&&star.parentElement;
 if(star&&lis.length>1){var prev=lis[lis.indexOf(star)-1]; if(R(star).t<R(prev).b-1||Math.abs(R(star).l-R(ul).l)>1) res.bad.push('star:notownrow');}
 var line=document.querySelector('.ks-product-page .ks-pdp-availability-line'), ic=line&&line.querySelector('.icon-delivery-2'), pill=line&&line.querySelector('.ks-availability');
 if(!line||!ic||!pill){res.bad.push('truck:missing');}
 else{var c1=R(ic), c2=R(pill); res.truck=Math.round(((c1.t+c1.b)/2-(c2.t+c2.b)/2)*10)/10; if(Math.abs(res.truck)>2) res.bad.push('truck:'+res.truck);}
 res.overflowX=document.documentElement.scrollWidth>innerWidth+1;
 return JSON.stringify(res);
})()
'@
    # Disponibilita numerica (cliente autenticato con DispoTipo=2): markup del helper iniettato nella riga del furgone.
    $numeric = @'
(function(){var line=document.querySelector('.ks-product-page .ks-pdp-availability-line'), pill=line&&line.querySelector('.ks-availability'); if(!pill) return '99';
var h='<span class="ks-availability ks-availability--numeric" role="status"><span class="ks-availability__metrics"><span class="ks-availability__metric is-available"><span class="ks-availability__label">Disponibili</span><strong class="ks-availability__value">12</strong></span><span class="ks-availability__metric is-committed"><span class="ks-availability__label">Impegnati</span><strong class="ks-availability__value">3</strong></span><span class="ks-availability__metric is-incoming"><span class="ks-availability__label">In arrivo</span><strong class="ks-availability__value">40</strong></span></span><span class="ks-availability__status is-available"><span class="ks-availability__dot" aria-hidden="true"></span><span class="ks-availability__status-text">Disponibile</span></span></span>';
pill.outerHTML=h; var ic=line.querySelector('.icon-delivery-2').getBoundingClientRect(), m=line.querySelector('.ks-availability__metric').getBoundingClientRect();
return String(Math.round(((ic.top+ic.bottom)/2-(m.top+m.bottom)/2)*10)/10);})()
'@
    # Condividi aperto (senza clic: Edge aprirebbe la condivisione di sistema): a tutta riga, nessun altro riquadro cresce
    # (con righe uguali, grid-auto-rows 1fr, tutte prenderebbero l'altezza del pannello).
    $share = @'
(function(){var nav=document.querySelector('.ks-product-page .ks-pdp-tools'), d=nav&&nav.querySelector('details.ks-pdp-share'); if(!d) return 'noshare';
function hs(){return [].slice.call(nav.children).filter(function(e){return e!==d&&e.getBoundingClientRect().height>0;}).map(function(e){return e.getBoundingClientRect().height;});}
var before=hs(); d.open=true; var w=Math.round(d.getBoundingClientRect().width), nw=Math.round(nav.getBoundingClientRect().width), after=hs(); d.open=false;
var grown=after.filter(function(h,i){return h>before[i]+1;}).length;
return (Math.abs(w-nw)<=1?'full':'part'+w+'/'+nw)+';'+(grown===0?'notgrown':'grown '+before.map(Math.round).join(',')+' -> '+after.map(Math.round).join(','));})()
'@
    $expect = @{
        320 = @{ u = 'n|is|p'; a = 'is|p' }; 360 = @{ u = 'n|isp'; a = 'isp' }; 390 = @{ u = 'n|isp'; a = 'isp' }; 430 = @{ u = 'n|isp'; a = 'isp' }
    }
    $runs = @(@(320, 700, $true), @(360, 780, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $true), @(1280, 900, $false))
    foreach ($s in $runs) {
        $w = $s[0]
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            foreach ($p in @(@('u', $UnavailableProductId), @('a', $AvailableProductId))) {
                Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $p[1]) | Out-Null
                Start-Sleep -Seconds 2
                $null = Invoke-KsJs $b "(function(){document.querySelectorAll('.wow').forEach(function(e){e.style.visibility='visible';e.style.animation='none';e.classList.remove('wow')});return 1})()"
                $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                $tag = "L$w-$($p[0])"
                Check ($m.bad.Count -eq 0) ("$tag bersagli, testo intero, righe uguali, separatori, stelle, furgone " + ($m.bad -join ' '))
                Check (-not $m.overflowX) "$tag nessuno scorrimento orizzontale"
                if ($w -lt 768) {
                    Check ($m.toolsDisplay -eq 'flex' -and $m.kinds -eq $expect[$w][$p[0]]) ("$tag disposizione degli strumenti " + $m.kinds)
                    Check ($m.gapBeforeSections -le 28 -and $m.gapAbovePhoto -le 20) ("$tag bianco prima delle sezioni " + $m.gapBeforeSections + ', sopra la foto ' + $m.gapAbovePhoto)
                    # Etichette intere: "Richiedi informazioni" + "su WhatsApp" occupano tre righe in una colonna da 104 px (riquadro 90 px).
                    if ($p[0] -eq 'u' -and $w -eq 390) { Check ($m.toolsHeight -le 150) ("$tag strumenti compatti " + $m.toolsHeight + ' px (prima 186)') }
                    $sh = [string](Invoke-KsJs $b $share)
                    Check ($sh -eq 'full;notgrown') ("$tag condividi aperto " + $sh)
                } else {
                    Check ($m.toolsDisplay -eq 'grid' -and $m.pads -eq '50px/50px/40px' -and $m.kinds.StartsWith($(if ($p[0] -eq 'u') { 'n' } else { 'i' }))) ("$tag tablet/desktop come prima " + $m.toolsDisplay + ' ' + $m.pads + ' ' + $m.kinds)
                    if ($p[0] -eq 'u' -and $w -eq 1280) { Check ([Math]::Abs($m.navHeight - 255) -le 2) ("$tag altezza degli strumenti invariata " + $m.navHeight) }
                }
                if ($p[0] -eq 'a') {
                    $n = [double]([string](Invoke-KsJs $b $numeric))
                    Check ([Math]::Abs($n) -le 2) ("$tag furgone sulla prima riga della disponibilita numerica " + $n)
                }
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'PDP_UX_2B_PASS'
