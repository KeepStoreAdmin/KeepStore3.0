[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (emulazione del telefono sotto 1000 px).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [int[]]$Widths = @(320, 360, 390, 414, 576, 640, 768, 992, 1280),
    # Fotografia della stable (altezza del titolo e del resto della sezione, fila delle schede esclusa) e confronto.
    [string]$CaptureBaseline = '',
    [string]$BaselineFile = ''
)

# HOME-CAROUSEL-CONTROLS-1A - HOME, frecce e pallini dei caroselli comodi da toccare (06/12/2026).
# Prima (LAB, stable a75f70a0): frecce 16x16 px (10x16 la precedente), pallini 8x8 (10x10 fra 768 e 991), passo 18 px.
# Ora frecce 44x44 a ogni larghezza; pallini con area di tocco 24x24 e punto visibile invariato (padding + content-box).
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
    $out = $text.Replace($old, $new)
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}

# ---- Controlli di sorgente ----
function Get-Block([string]$aspx) {
    $i = $aspx.IndexOf('/* HOME-CAROUSEL-CONTROLS-1A')
    if ($i -lt 0) { return '' }
    $j = $aspx.IndexOf('/* /HOME-CAROUSEL-CONTROLS-1A */', $i)
    if ($j -lt 0) { return '' }
    return $aspx.Substring($i, $j - $i)
}
function Test-Source([string]$aspx) {
    $errors = New-Object System.Collections.Generic.List[string]
    $blk = Get-Block $aspx
    if (-not $blk) { $errors.Add('S01 blocco assente'); return $errors }
    $nav = 'body.ks-page-home #ksHomePage .flat-title .box-btn-slide > .nav-swiper {'
    $dot = 'body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet {'
    if (-not $blk.Contains($nav)) { $errors.Add('S01 regola delle frecce assente') }
    if (-not $blk.Contains($dot)) { $errors.Add('S01 regola dei pallini assente (anche le Marche, a ogni larghezza)') }
    if ($blk -match '(?i)\bdisplay\s*:') { $errors.Add('S02 display impostato: rimostrerebbe le frecce e i pallini bloccati da Swiper') }
    foreach ($s in @('width: 44px;', 'height: 44px;', 'flex: 0 0 44px;', 'border-radius: 50%;', 'touch-action: manipulation;',
                     'box-sizing: content-box;', 'padding: 8px;', 'background-clip: content-box;', 'outline-offset: -2px;', 'padding: 7px;',
                     'margin-top: 8px;', '@media (forced-colors: active) {')) {
        if (-not $blk.Contains($s)) { $errors.Add('S03 regola senza ' + $s) }
    }
    if ($blk -match '!important') { $errors.Add('S04 !important non necessario') }
    if (-not $aspx.Contains('<style id="ksHomeCarouselControlStyles">')) { $errors.Add('S05 blocco <style> senza id') }
    return $errors
}

$aspx = Read-Repo 'Default.aspx'
$src = @(Test-Source $aspx)
Check ($src.Count -eq 0) ('S01-S05 sorgente: ' + ($src -join '; '))
if ($src.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 frecce piccole'        = { param($a) Mutate $a '  width: 44px;' '  width: 16px;' 'M01' }
        'M02 display sulle frecce'  = { param($a) Mutate $a '  touch-action: manipulation;' "  touch-action: manipulation;`n  display: flex;" 'M02' }
        'M03 senza content-box'     = { param($a) Mutate $a '  box-sizing: content-box;' '' 'M03' }
        'M04 senza background-clip' = { param($a) Mutate $a '  background-clip: content-box;' '' 'M04' }
        'M05 padding 4'             = { param($a) Mutate $a '  padding: 8px;' '  padding: 4px;' 'M05' }
        'M06 solo sotto 992'        = { param($a) Mutate $a 'body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet {' 'body.ks-page-home #ksHomePage .d-lg-none.sw-dot-default .swiper-pagination-bullet {' 'M06' }
        'M07 anello esterno'        = { param($a) Mutate $a '  outline-offset: -2px;' '  outline-offset: 2px;' 'M07' }
    }
    foreach ($name in $mutants.Keys) {
        $m = & $mutants[$name] $aspx
        Check (@(Test-Source $m).Count -gt 0) ('mutante respinto: ' + $name)
    }
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Geometria: frecce visibili >= 44x44 dentro la riga del titolo, senza sovrapposizioni; pallini visibili >= 24x24 senza
    # sovrapposizione, punto visibile (riquadro del contenuto, senza padding ne bordo) 8/20 sotto 768, 10/24 da 768.
    # Restituisce "errori nav=N dots=N|sezione:titolo/resto/pallini,..." (resto = sezione meno titolo e fila delle schede).
    $geoFn = @'
(function(){
  function r(e){return e.getBoundingClientRect()}
  function inter(a,b){var w=Math.min(a.right,b.right)-Math.max(a.left,b.left),h=Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top);return (w>0.5&&h>0.5)}
  function inside(x,o){return x.left>=o.left-0.5&&x.right<=o.right+0.5&&x.top>=o.top-0.5&&x.bottom<=o.bottom+0.5}
  function vis(e){var cs=getComputedStyle(e);return cs.display!=='none'&&cs.visibility!=='hidden'&&r(e).width>0}
  function px(v){return parseFloat(v)||0}
  var bad=[],hs=[],nav=0,dots=0,small=innerWidth<768;
  [].slice.call(document.querySelectorAll('#ksHomePage section')).forEach(function(s){
    if(getComputedStyle(s).display==='none'||r(s).height===0)return;
    var sid=(s.id||'sec').replace('MainContent_','');var t=s.querySelector('.flat-title');
    var navs=[].slice.call(s.querySelectorAll('.flat-title .box-btn-slide > .nav-swiper')).filter(vis);
    navs.forEach(function(n){nav++;var rn=r(n);if(rn.width<43.5||rn.height<43.5)bad.push(sid+':freccia '+Math.round(rn.width)+'x'+Math.round(rn.height));
      if(!inside(rn,r(t)))bad.push(sid+':freccia fuori dal titolo');
      [].slice.call(t.querySelectorAll('a,h5,p')).forEach(function(o){if(vis(o)&&inter(rn,r(o)))bad.push(sid+':freccia sopra '+o.tagName)});});
    if(navs.length===2&&inter(r(navs[0]),r(navs[1])))bad.push(sid+':frecce sovrapposte');
    var bs=[].slice.call(s.querySelectorAll('.swiper-pagination-bullet')).filter(vis);
    bs.forEach(function(b,i){dots++;var rb=r(b);if(rb.width<23.5||rb.height<23.5)bad.push(sid+':pallino '+Math.round(rb.width)+'x'+Math.round(rb.height));
      var cs=getComputedStyle(b);var cw=rb.width-px(cs.paddingLeft)-px(cs.paddingRight)-px(cs.borderLeftWidth)-px(cs.borderRightWidth);
      var ch=rb.height-px(cs.paddingTop)-px(cs.paddingBottom)-px(cs.borderTopWidth)-px(cs.borderBottomWidth);
      var act=b.classList.contains('swiper-pagination-bullet-active');var ew=act?(small?20:24):(small?8:10),eh=small?8:10;
      if(Math.abs(cw-ew)>0.5||Math.abs(ch-eh)>0.5)bad.push(sid+':punto '+cw.toFixed(1)+'x'+ch.toFixed(1)+' atteso '+ew+'x'+eh);
      if(i>0&&inter(r(bs[i-1]),rb))bad.push(sid+':pallini sovrapposti');});
    var wr=s.querySelector('.swiper-wrapper');
    if(wr&&t)hs.push(sid+':'+Math.round(r(t).height)+'/'+Math.round(r(s).height-r(wr).height-r(t).height)+'/'+(bs.length?1:0));
  });
  return (bad.length?bad.join(' '):'ok')+' nav='+nav+' dots='+dots+'|'+hs.join(',');
})()
'@ -replace "`r`n", "`n"
    # Clic vero (CDP) a 5 px dal bordo sinistro, a meta altezza: fuori dall'icona e dal punto di prima, dentro il cerchio. Restituisce "indice prima/dopo".
    function Click-At($b, [string]$selector, [string]$section) {
        $pt = [string](Invoke-KsJs $b ("(function(){var s=document.getElementById('" + $section + "');var e=s.querySelector('" + $selector + "');if(!e)return 'none';e.scrollIntoView({block:'center',behavior:'instant'});var q=e.getBoundingClientRect();var x=q.left+5,y=q.top+q.height/2;var h=document.elementFromPoint(x,y);if(!h||!(h===e||e.contains(h)))return 'miss '+(h?h.className:'');return x+','+y})()"))
        if (-not ($pt -match '^[0-9.]+,[0-9.]+$')) { return 'NOHIT ' + $pt }
        $xy = $pt.Split(',')
        $before = [string](Invoke-KsJs $b ("document.querySelector('#" + $section + " .swiper').swiper.activeIndex"))
        foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = [double]$xy[0]; y = [double]$xy[1]; button = 'left'; clickCount = 1 } }
        Start-Sleep -Milliseconds 1200
        $after = [string](Invoke-KsJs $b ("document.querySelector('#" + $section + " .swiper').swiper.activeIndex"))
        return $before + '/' + $after
    }
    $baseline = @{}
    if ($BaselineFile) { foreach ($line in [IO.File]::ReadAllLines($BaselineFile)) { $kv = $line.Split('='); $baseline[$kv[0]] = $kv[1] } }
    $captured = New-Object System.Collections.Generic.List[string]
    foreach ($w in $Widths) {
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $w -Height 900 -Mobile:($w -lt 1000)
        try {
            # Pagina in primo piano: senza, requestAnimationFrame non gira e WOW.js lascia i titoli nascosti.
            $null = Invoke-KsCdp $b 'Page.bringToFront' @{}
            $null = Invoke-KsCdp $b 'Emulation.setFocusEmulationEnabled' @{ enabled = $true }
            Open-KsUrl $b $BaseUrl | Out-Null; Start-Sleep -Milliseconds 2000
            $null = Invoke-KsJs $b '(async function(){for(var y=0;y<document.body.scrollHeight;y+=300){scrollTo(0,y);await new Promise(function(r){setTimeout(r,150)})}scrollTo(0,0);return 1})()'
            Start-Sleep -Milliseconds 1500
            $res = [string](Invoke-KsJs $b $geoFn.Trim())
            $p = $res.LastIndexOf('|')
            $head = $res.Substring(0, $p); $hs = $res.Substring($p + 1)
            $captured.Add([string]$w + '=' + $hs)
            if ($CaptureBaseline) { continue }
            $expDots = $(if ($w -lt 992) { 'dots=[1-9]' } else { 'dots=0' })
            Check ($head.StartsWith('ok ') -and $head -match 'nav=6' -and $head -match $expDots) ("L01 $w geometria: " + $head)
            if ($BaselineFile) {
                if (-not $baseline.ContainsKey([string]$w)) { Check $false ("L05 $w senza fotografia") }
                else {
                    $old = @{}; foreach ($e in $baseline[[string]$w].Split(',')) { $kv = $e.Split(':'); $old[$kv[0]] = $kv[1] }
                    $grow = $(if ($w -lt 768) { 8 } else { 6 })
                    foreach ($e in $hs.Split(',')) {
                        $kv = $e.Split(':'); $id = $kv[0]; $n = $kv[1].Split('/')
                        if (-not $old.ContainsKey($id)) { Check $false ("L05 $w $id senza fotografia"); continue }
                        $o = $old[$id].Split('/')
                        # Fra 576 e 619 le frecce di Occasione e Novita vanno sotto il pulsante del catalogo (+44 e lo spazio di 10, al massimo +54); altrove titolo identico.
                        $titleOk = $(if ($id -eq 'HomeLegacyBestSection') { ([int]$n[0] -ge [int]$o[0]) -and ([int]$n[0] -le [int]$o[0] + 30) }
                                     elseif ($w -ge 576 -and $w -lt 620) { ([int]$n[0] -ge [int]$o[0]) -and ([int]$n[0] -le [int]$o[0] + 54) }
                                     else { [int]$n[0] -eq [int]$o[0] })
                        $restOk = ([int]$n[1] -eq [int]$o[1] + $(if ($o[2] -eq '1') { $grow } else { 0 }))
                        Check ($titleOk -and $restOk) ("L05 $w $id titolo/resto/pallini " + $kv[1] + ' (stable ' + $old[$id] + ')')
                    }
                }
            }
            # Clic agli angoli: la freccia "successiva" di Occasione e, dove ci sono, il pallino 2 di Novita.
            $c1 = Click-At $b '.flat-title .nav-next-products' 'MainContent_HomeOffersSection'
            Check ($c1 -match '^(\d+)/(\d+)$' -and [int]$Matches[2] -gt [int]$Matches[1]) ("L02 $w angolo della freccia scorre: " + $c1)
            if ($w -lt 992) {
                $c2 = Click-At $b '.swiper-pagination-bullet:nth-child(2)' 'MainContent_HomeFeaturedProductsSection'
                Check ($c2 -match '^(\d+)/(\d+)$' -and [int]$Matches[2] -gt [int]$Matches[1]) ("L03 $w angolo del pallino 2 scorre: " + $c2)
            }
            # Freccia bloccata (nulla da scorrere): resta nascosta.
            $lock = [string](Invoke-KsJs $b "(function(){var n=document.querySelector('#MainContent_HomeOffersSection .nav-prev-products');n.classList.add('swiper-button-lock');var d=getComputedStyle(n).display;n.classList.remove('swiper-button-lock');return d})()")
            Check ($lock -eq 'none') ("L04 $w freccia bloccata nascosta: " + $lock)
        } finally { Stop-KsBrowser $b }
    }
    if ($CaptureBaseline) { [IO.File]::WriteAllLines($CaptureBaseline, $captured.ToArray()); Write-Output ('BASELINE ' + $CaptureBaseline) }
}

if ($script:failures -gt 0) { Write-Output ('FAILURES=' + $script:failures); exit 1 }
Write-Output 'ALL PASS'
