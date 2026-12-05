[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 360/390/430, 744, tablet emulato 820 e 1024, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$EvidenceDirectory = ''
)

# HOME-REDESIGN-2B - reparti e categorie della HOME (04/12/2026).
# Telefono: da 7 reparti due righe scorrevoli con la colonna successiva tagliata (si capisce che si scorre), con 1-6 reparti griglia ferma;
# nomi interi (niente maiuscolo forzato, fino a 3 righe, parole non spezzate); spazio per l'anello del focus; intestazione dei reparti
# compatta; categorie a pillola su una fila. Icona con alt vuoto (il nome e gia nel testo del link). Regole al loro posto nei blocchi
# KS-A04-HOME-VETRINA-1A e nella regola base del titolo, non in coda al file.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera (cascata completa).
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
function Get-PhoneBlock([string]$css) {
    $a = $css.IndexOf('/* ===== KS-A04-HOME-VETRINA-1A')
    $z = $css.IndexOf('/* ===== KS-A04-HOME-VETRINA-2A', [Math]::Max(0, $a))
    if ($a -lt 0 -or $z -lt $a) { return '' }
    return ([regex]::Replace($css.Substring($a, $z - $a), '(?s)/\*.*?\*/', ''))
}
function Get-Rule([string]$block, [string]$selector) {
    return [regex]::Match($block, '(?s)(?:^|\n)\s*' + [regex]::Escape($selector) + ' \{([^}]*)\}').Groups[1].Value
}
$P = 'body.ks-page-home #ksHomePage '

# S01 telefono: due righe scorrevoli, colonne esplicite azzerate, colonna in frazione della larghezza (3 intere + bordo della quarta).
function Test-TwoRows([string]$css) {
    $r = Get-Rule (Get-PhoneBlock $css) ($P + '.ks-home-category-grid')
    return ($r -match 'display: grid;' -and $r -match 'grid-auto-flow: column;' -and $r -match 'grid-template-columns: none;' -and
            $r -match 'grid-template-rows: repeat\(2, auto\);' -and $r -match 'grid-auto-columns: min\(calc\(\(100% - 20px\) / 3\.4\), 140px\);' -and
            $r -match 'overflow-x: auto;' -and $r -notmatch 'flex-wrap' -and $r -match 'margin: 0 -8px;' -and $r -match 'padding: 8px 8px 12px;')
}
# S02 con 1-6 reparti griglia ferma per righe, nessuno scorrimento.
function Test-FewSectors([string]$css) {
    $b = Get-PhoneBlock $css
    $m = [regex]::Match($b, '(?s)((?:\s*body\.ks-page-home #ksHomePage \.ks-home-adaptive-discovery\[data-ks-sector-count="\d"\] \.ks-home-category-grid,?)+) \{([^}]*)\}')
    if (-not $m.Success) { return $false }
    foreach ($n in 1..6) { if ($m.Groups[1].Value -notmatch ('\[data-ks-sector-count="' + $n + '"\]')) { return $false } }
    $r = $m.Groups[2].Value
    return ($r -match 'grid-auto-flow: row;' -and $r -match 'grid-template-rows: none;' -and $r -match 'grid-template-columns: repeat\(3, minmax\(0, 1fr\)\);' -and $r -match 'overflow-x: visible;')
}
# S03 nomi interi: nessun maiuscolo forzato nella regola base, sul telefono fino a 3 righe e parole non spezzate a meta.
function Test-Names([string]$css) {
    $base = [regex]::Match($css, '(?s)\nbody\.ks-page-home \.ks-home-category-title \{([^}]*)\}').Groups[1].Value
    $r = Get-Rule (Get-PhoneBlock $css) ($P + '.ks-home-category-title')
    return ($base -ne '' -and $base -notmatch 'text-transform' -and $r -match '-webkit-line-clamp: 3;' -and $r -match 'overflow-wrap: break-word;')
}
# S04 categorie: pillole su una fila scorrevole, bersaglio di almeno 44 px, spazio per il focus.
function Test-Categories([string]$css) {
    $b = Get-PhoneBlock $css
    $list = Get-Rule $b ($P + '.ks-home-direct-category-list')
    $li = Get-Rule $b ($P + '.ks-home-direct-category-list > li')
    $link = Get-Rule $b ($P + '.ks-home-direct-category-link')
    return ($list -match 'flex-wrap: nowrap;' -and $list -match 'overflow-x: auto;' -and $list -match 'margin: 0 -8px;' -and $list -match 'padding: 8px 8px 12px;' -and
            $li -match 'flex: 0 0 auto;' -and $link -match 'display: inline-flex;' -and $link -match 'min-height: 44px;' -and $link -match 'border-radius: 22px;')
}
# S05 intestazione dei reparti sul telefono: titolo e link sulla stessa riga (a capo se serve), sottotitolo nascosto, link di almeno 44 px.
function Test-Header([string]$css) {
    $b = Get-PhoneBlock $css
    $ft = Get-Rule $b ($P + '.ks-home-categories .flat-title')
    return ($ft -match 'flex-direction: row;' -and $ft -match 'flex-wrap: wrap;' -and
            (Get-Rule $b ($P + '.ks-home-categories .flat-title p')) -match 'display: none;' -and
            (Get-Rule $b ($P + '.ks-home-categories .flat-title .tf-btn')) -match 'min-height: 44px;')
}
# S06 icona del reparto con alt vuoto: il nome e gia il testo del link (prima veniva letto due volte).
function Test-Alt([string]$vb) {
    $f = [regex]::Match($vb, '(?s)Protected Function RenderHomeSectorMedia\(.*?End Function').Value
    return ($f -match "alt='' loading='lazy'" -and $f -notmatch 'Dim alt As String')
}
# S07 versione del foglio di stile cambiata.
function Test-Version([string]$master) { return ($master -match 'theme-overrides\.css"\) & "\?v=(?:20261204-home-redesign-2[bc]|20261205-home-cart-hover1a)"') }

$css = Read-Repo 'Public\assets\keepstore\css\theme-overrides.css'
$vb = Read-Repo 'Default.aspx.vb'
$master = Read-Repo 'Page.master'
Check (Test-TwoRows $css) 'S01 phone: departments in two scrolling rows, explicit columns reset'
Check (Test-FewSectors $css) 'S02 phone: 1-6 departments in a still grid'
Check (Test-Names $css) 'S03 names whole: no forced uppercase, 3 lines, words not split'
Check (Test-Categories $css) 'S04 phone: categories as pills in one scrolling row'
Check (Test-Header $css) 'S05 phone: compact departments header'
Check (Test-Alt $vb) 'S06 department icon alt empty'
Check (Test-Version $master) 'S07 stylesheet version'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-TwoRows (Mutate $css '    grid-template-columns: none;
    grid-template-rows: repeat(2, auto);' '    grid-template-rows: repeat(2, auto);' 'M01')) 'M01 explicit columns survive'
    Detected (Test-Names (Mutate $css '  font-weight: 700;
  display: -webkit-box;
  -webkit-line-clamp: 2;' '  font-weight: 700;
  text-transform: uppercase;
  display: -webkit-box;
  -webkit-line-clamp: 2;' 'M02')) 'M02 forced uppercase back'
    Detected (Test-Names (Mutate $css '    -webkit-line-clamp: 3;' '    -webkit-line-clamp: 2;' 'M03')) 'M03 names cut at two lines'
    Detected (Test-FewSectors (Mutate $css ',
  body.ks-page-home #ksHomePage .ks-home-adaptive-discovery[data-ks-sector-count="6"] .ks-home-category-grid {' ' {' 'M04')) 'M04 six departments scroll'
    Detected (Test-Alt (Mutate $vb "alt='' loading='lazy'" "alt='"" & SafeText(description) & ""' loading='lazy'" 'M05')) 'M05 icon alt repeats the name'
    Detected (Test-Version ($master -replace 'theme-overrides\.css"\) & "\?v=[^"]+"', 'theme-overrides.css") & "?v=20261204-home-redesign-2a"')) 'M06 stylesheet version unchanged'
    Detected (Test-TwoRows (Mutate $css '    grid-auto-columns: min(calc((100% - 20px) / 3.4), 140px);
    gap: 10px;
    overflow-x: auto;' '    grid-auto-columns: min(calc((100% - 20px) / 3.4), 140px);
    gap: 10px;
    overflow-x: hidden;' 'M07')) 'M07 departments rail cannot scroll'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    # Altezza di reparti + categorie misurata sulla stable 9b6d0788 prima del task (proposta.md e decisione.md).
    $before = @{ 360 = 530; 390 = 530; 430 = 510; 744 = 506; 1256 = 581 }
    $probe = @'
(function(){
 var out={w:innerWidth, overflowX: document.documentElement.scrollWidth>innerWidth+1};
 var s=document.querySelector('section.ks-home-categories'), d=document.querySelector('section.ks-home-direct-categories');
 var g=s.querySelector('.ks-home-category-grid'), gr=g.getBoundingClientRect();
 var cards=Array.from(g.querySelectorAll('.ks-home-category-card')); out.count=cards.length;
 out.full=cards.filter(function(c){var r=c.getBoundingClientRect();return r.left>=gr.left-1&&r.right<=gr.right+1;}).length;
 out.partial=cards.filter(function(c){var r=c.getBoundingClientRect();return r.left<gr.right-8&&r.right>gr.right+1;}).length;
 out.cut=[]; out.split=[]; out.small=[];
 var cv=document.createElement('canvas').getContext('2d');
 cards.forEach(function(c){var t=c.querySelector('.ks-home-category-title'); var cs=getComputedStyle(t); var name=t.textContent.trim();
   if(t.scrollHeight>t.clientHeight+1) out.cut.push(name);
   if(cs.textTransform==='uppercase') out.cut.push('UPPER '+name);
   cv.font=cs.fontWeight+' '+cs.fontSize+' '+cs.fontFamily; name.split(/\s+/).forEach(function(w){ if(cv.measureText(w).width>t.clientWidth+0.5) out.split.push(w); });
   var r=c.getBoundingClientRect(); if(r.height<44||r.width<44) out.small.push(name);});
 var first=cards[0]; first.focus(); var fs=getComputedStyle(first); var ext=parseFloat(fs.outlineWidth)+parseFloat(fs.outlineOffset); var fr=first.getBoundingClientRect(); gr=g.getBoundingClientRect();
 out.focusInside= fs.outlineStyle==='none' || (fr.left-ext>=gr.left-0.5 && fr.top-ext>=gr.top-0.5 && fr.bottom+ext<=gr.bottom+0.5); first.blur();
 out.depH=Math.round(s.getBoundingClientRect().height);
 out.catH=d&&d.offsetParent?Math.round(d.getBoundingClientRect().height):0;
 if(d&&d.offsetParent){var li=Array.from(d.querySelectorAll('li')); var tops={}; li.forEach(function(x){tops[Math.round(x.getBoundingClientRect().top)]=1;}); out.catRows=Object.keys(tops).length;
   out.catSmall=li.filter(function(x){return x.querySelector('a').getBoundingClientRect().height<44;}).length;}
 var link=s.querySelector('.flat-title .tf-btn'); out.linkH=link&&link.offsetParent?Math.round(link.getBoundingClientRect().height):-1;
 var sub=s.querySelector('.flat-title p'); out.subVisible=!!(sub&&sub.offsetParent);
 return JSON.stringify(out);
})()
'@
    $few = @'
(function(){
 var s=document.querySelector('section.ks-home-categories'); var g=s.querySelector('.ks-home-category-grid');
 Array.from(g.querySelectorAll('.ks-home-category-card')).slice(4).forEach(function(c){c.remove();});
 s.setAttribute('data-ks-sector-count','4');
 var cards=Array.from(g.querySelectorAll('.ks-home-category-card')); var tops={}; cards.forEach(function(c){var t=Math.round(c.getBoundingClientRect().top); tops[t]=(tops[t]||0)+1;});
 var rows=Object.keys(tops).sort(function(a,b){return a-b;}).map(function(k){return tops[k];});
 return JSON.stringify({scroll:g.scrollWidth>g.clientWidth+1, rows:rows, firstRowFirst: Math.round(cards[1].getBoundingClientRect().top)===Math.round(cards[0].getBoundingClientRect().top)});
})()
'@
    $sizes = @(@(360, 780, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $false), @(820, 1180, $true), @(1024, 1366, $true), @(1280, 900, $false))
    foreach ($s in $sizes) {
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            Open-KsUrl $b $BaseUrl | Out-Null
            Start-Sleep -Seconds 3
            $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
            $w = [int]$m.w
            Check (-not $m.overflowX) "L01 $w no horizontal scroll of the page"
            Check (@($m.cut).Count -eq 0 -and @($m.split).Count -eq 0) ("L02 $w department names whole (cut: " + (@($m.cut) -join ', ') + '; split: ' + (@($m.split) -join ', ') + ')')
            Check (@($m.small).Count -eq 0) "L03 $w department tiles at least 44 px"
            Check ($m.focusInside -eq $true) "L04 $w focus ring of the first department not clipped"
            if ($w -lt 768) {
                Check ($m.count -lt 7 -or ($m.full -ge 5 -and $m.partial -ge 1)) ("L05 $w {0} departments: {1} whole and {2} cut at the edge (scroll is visible)" -f $m.count, $m.full, $m.partial)
                Check ($m.catRows -eq 1 -and $m.catSmall -eq 0) "L06 $w categories in one row, pills at least 44 px"
                Check ($m.linkH -ge 44 -and -not $m.subVisible) "L07 $w compact departments header (link $($m.linkH) px)"
            }
            if ($before.ContainsKey($w)) { Check (($m.depH + $m.catH) -le $before[$w] + 40) ("L08 $w departments + categories {0} px (before {1})" -f ($m.depH + $m.catH), $before[$w]) }
            if ($EvidenceDirectory) {
                Invoke-KsJs $b "document.querySelector('section.ks-home-categories').scrollIntoView();" | Out-Null
                Start-Sleep -Milliseconds 600
                Save-KsScreenshot $b (Join-Path $EvidenceDirectory ("home2b-$w.png")) | Out-Null
            }
            if ($w -eq 390) {
                $f = ([string](Invoke-KsJs $b $few)) | ConvertFrom-Json
                Check (-not $f.scroll -and (@($f.rows) -join ',') -eq '3,1' -and $f.firstRowFirst) ("L09 390 four departments: still grid by rows (" + (@($f.rows) -join ',') + ')')
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { throw ('FAILURES=' + $script:failures) }
Write-Output 'ALL PASS'
