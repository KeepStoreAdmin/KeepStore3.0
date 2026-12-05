[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320/390/430, tablet 768, 1024, desktop 1280).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Prodotto con gruppo di 4 articoli acquistabili e senza recensioni; prodotto con una recensione (il gruppo non si prova li).
    [int]$EmptyReviewsProductId = 20033,
    [int]$WithReviewsProductId = 20206
)

# PDP-UX-2C - scheda prodotto: "Spesso acquistati insieme", Descrizione e Recensioni (04/12/2026).
# Sotto 1280 px il gruppo e un elenco (foto 72 px + testo, una colonna sul telefono, due sul tablet) con totale e
# pulsante subito sotto, non piu una riga che scorre con il pulsante fuori vista; caselle finte tolte, pulsante
# "Acquista tutti", titoli quasi neri. Descrizione allineata a sinistra. Recensioni: riassunto vuoto nascosto, modulo
# in un "details" chiuso che il server apre dopo un invio rifiutato, valutazione senza scelta iniziale.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser sulla pagina vera (nessuna recensione salvata).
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

$buttonLabel = 'Acquista tutti gli articoli del gruppo'
# S01 markup del gruppo, del widget e del modulo delle recensioni, versione del foglio.
function Test-Markup([string]$aspx) {
    $bundle = Get-Block $aspx '<asp:PlaceHolder ID="phBundleSection"' '</asp:PlaceHolder>'
    $form = Get-Block $aspx '<div class="reply-comment style-1 ks-review-form-wrap">' '<a class="link text-secondary d-inline-flex mt-3" href="Contattaci.aspx">'
    $ddl = Get-Block $form '<asp:DropDownList ID="ddlReviewRating"' '</asp:DropDownList>'
    return ($bundle -ne '' -and $form -ne '' -and $ddl -ne '' -and
            -not $bundle.Contains('checkbox-item') -and
            $bundle.Contains('<span class="icon" aria-hidden="true"><i class="icon-plus fs-28"></i></span>') -and
            $bundle.Contains('<p class="body-text-3 text-center">Totale: <span class="text-primary">') -and
            $bundle -match ('(?s)aria-label="' + $buttonLabel + '" title="' + $buttonLabel + '">\s*Acquista tutti\s*<i class="icon-cart-2"') -and
            $aspx.Contains('<div class="ks-review-widget<%= ReviewWidgetStateClass %>">') -and
            $form -match '(?s)^<div class="reply-comment style-1 ks-review-form-wrap">\s*<h3 class="ks-pdp-review-form-title mb-2">Lascia una recensione</h3>\s*<details class="ks-review-form-details"<%= ReviewFormOpenAttribute %>>\s*<summary class="tf-btn btn-line ks-review-form-toggle">Scrivi una recensione</summary>' -and
            $form -match '(?s)<asp:LinkButton ID="btnReviewSubmit".*</asp:LinkButton>\s*</div>\s*</details>\s*$' -and
            $ddl -match '(?s)^<asp:DropDownList ID="ddlReviewRating" runat="server" CssClass="form-select">\s*<asp:ListItem Value="" Text="Scegli una valutazione" />\s*<asp:ListItem Value="5" Text="5 stelle" />' -and
            $aspx.Contains('css/product-ui.css") %>?v=20261204-pdp-ux-2c"'))
}
# S02 code-behind: riassunto nascosto senza recensioni e in errore di lettura; modulo aperto dopo ogni invio rifiutato.
function Test-Code([string]$vb) {
    $bind = Get-Block $vb 'Private Sub BindProductReviews()' 'Private Sub SetReviewDefaults()'
    $defaults = Get-Block $vb 'Private Sub SetReviewDefaults()' 'End Sub'
    $submit = Get-Block $vb 'Protected Sub btnReviewSubmit_Click(' 'Private Function ValidateReviewInput('
    $catch = Get-Block $bind 'Catch ex As Exception' 'End Try'
    $opened = ([regex]::Matches($submit, 'LoadPage\(\)\s*\n\s*_reviewFormOpen = True\s*\n')).Count
    return ($bind -ne '' -and $submit -ne '' -and
            $vb -match '(?s)Protected ReadOnly Property ReviewWidgetStateClass As String\s*Get\s*Return If\(_reviewSummaryHidden, " ks-review-widget--empty", String\.Empty\)' -and
            $vb -match '(?s)Protected ReadOnly Property ReviewFormOpenAttribute As String\s*Get\s*Return If\(_reviewFormOpen, " open", String\.Empty\)' -and
            $defaults.Contains('_reviewSummaryHidden = True') -and
            $bind.Contains("phReviewEmpty.Visible = (reviewCount = 0)`n            _reviewSummaryHidden = (reviewCount = 0)") -and
            $catch.Contains('_reviewSummaryHidden = True') -and
            $opened -eq 3)
}
# S03 stile: blocco KS-A04-PDP-UX-2C in fondo al foglio.
function Test-Style([string]$css) {
    $m = Get-Block $css '/* KS-A04-PDP-UX-2C' ''
    $list = Get-Block $m '@media screen and (max-width: 1279.98px) {' '@media screen and (min-width: 768px) and (max-width: 1279.98px) {'
    $tablet = Get-Block $m '@media screen and (min-width: 768px) and (max-width: 1279.98px) {' ''
    return ($m -ne '' -and $list -ne '' -and $tablet -ne '' -and
            $m.Contains(".ks-product-page .card-usually .ks-pdp-card-title,`n.ks-product-page .card-usually .ks-pdp-card-title:visited {`n  color: #1F2933 !important;") -and
            $m.Contains(".ks-product-page .card-usually .ks-pdp-card-title:hover,`n.ks-product-page .card-usually .ks-pdp-card-title:focus-visible {`n  color: #1F2933 !important;") -and
            $m.Contains(".ks-product-page .tab-des.ks-product-description {`n  display: block;") -and
            $m.Contains(".ks-product-page .tab-des.ks-product-description > * + * {`n  margin-top: 12px;") -and
            $m.Contains(".ks-product-page .ks-review-widget--empty .tab-rating-wrap {`n  display: none;") -and
            $m.Contains(".ks-product-page .ks-review-form-toggle {") -and $m.Contains("min-height: 44px;") -and
            $list.Contains(".ks-product-page .tab-usually {`n    display: grid;`n    grid-template-columns: minmax(0, 1fr);") -and
            $list.Contains("overflow-x: visible;") -and
            $list.Contains(".ks-product-page .tab-usually > .icon {`n    display: none;") -and
            $list.Contains(".ks-product-page .card-usually {`n    display: grid;`n    grid-template-columns: 72px minmax(0, 1fr);") -and
            $list.Contains("max-height: 2lh !important;`n    -webkit-line-clamp: 2 !important;") -and
            $list.Contains(".ks-product-page .box-total-btn {`n    grid-column: 1 / -1;") -and
            $tablet.Contains("grid-template-columns: repeat(2, minmax(0, 1fr));") -and
            $m -notmatch '@media \((?:max|min)-width')
}

$aspx = Read-Repo 'articolo.aspx'
$vb = Read-Repo 'articolo.aspx.vb'
$css = Read-Repo 'Public/assets/keepstore/css/product-ui.css'
Check (Test-Markup $aspx) 'S01 gruppo senza caselle, pulsante Acquista tutti, widget e modulo delle recensioni, versione del foglio'
Check (Test-Code $vb) 'S02 riassunto nascosto senza recensioni o in errore, modulo aperto dopo ogni invio rifiutato'
Check (Test-Style $css) 'S03 stile (elenco del gruppo sotto 1280, titoli, descrizione, recensioni)'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Style (Mutate $css "  .ks-product-page .tab-usually {`n    display: grid;" "  .ks-product-page .tab-usually {`n    display: flex;" 'M01')) 'M01 riga che scorre ripristinata'
    Detected (Test-Markup (Mutate $aspx '<div class="box-name">' '<div class="checkbox-item-wrap"><label><input type="checkbox" class="checkbox-item" checked="checked" disabled="disabled" /><span class="btn-checkbox"></span></label></div><div class="box-name">' 'M02')) 'M02 caselle finte di nuovo'
    Detected (Test-Style (Mutate $css ".ks-product-page .card-usually .ks-pdp-card-title:visited {`n  color: #1F2933 !important;" ".ks-product-page .card-usually .ks-pdp-card-title:visited {`n  color: inherit;" 'M03')) 'M03 titolo blu del tema'
    Detected (Test-Style (Mutate $css ".ks-product-page .tab-des.ks-product-description {`n  display: block;" ".ks-product-page .tab-des.ks-product-description {`n  display: flex;" 'M04')) 'M04 descrizione di nuovo flex'
    Detected (Test-Code (Mutate $vb "phReviewEmpty.Visible = (reviewCount = 0)`n            _reviewSummaryHidden = (reviewCount = 0)" "phReviewEmpty.Visible = (reviewCount = 0)`n            _reviewSummaryHidden = False" 'M05')) 'M05 riassunto vuoto visibile'
    Detected (Test-Markup (Mutate $aspx '<details class="ks-review-form-details"<%= ReviewFormOpenAttribute %>>' '<details class="ks-review-form-details" open>' 'M06')) 'M06 modulo sempre aperto'
    $firstOpen = [regex]::Match($vb, 'LoadPage\(\)\s*\n\s*_reviewFormOpen = True\s*\n')
    Detected (Test-Code ($vb.Remove($firstOpen.Index, $firstOpen.Length).Insert($firstOpen.Index, "LoadPage()`n"))) 'M07 modulo chiuso dopo un errore di validazione'
    Detected (Test-Markup (Mutate $aspx "<asp:ListItem Value=`"`" Text=`"Scegli una valutazione`" />`n" '' 'M08')) 'M08 5 stelle preselezionate'
    Detected (Test-Markup (Mutate $aspx 'css/product-ui.css") %>?v=20261204-pdp-ux-2c"' 'css/product-ui.css") %>?v=20261204-pdp-ux-2b"' 'M09')) 'M09 versione del foglio invariata'
    Detected (Test-Code (Mutate $vb "            _reviewSummaryHidden = True`n            rptProductReviews.DataSource = New List(Of ReviewItem)()" "            rptProductReviews.DataSource = New List(Of ReviewItem)()" 'M10')) 'M10 riassunto "0 / 5" in errore di lettura'
    Detected (Test-Style (Mutate $css "@media screen and (max-width: 1279.98px) {" "@media screen and (max-width: 767.98px) {" 'M11')) 'M11 elenco solo sul telefono (tablet con pulsante fuori vista)'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 var res={bad:[]}; function R(e){return e.getBoundingClientRect();}
 var row=document.querySelector('#prd-usually .tab-usually'); res.nobundle=!row;
 if(row){
 res.display=getComputedStyle(row).display;
 res.scroll=row.scrollWidth>row.clientWidth+1;
 var rr=R(row), cards=[].slice.call(row.querySelectorAll('.card-usually'));
 res.cards=cards.length; res.boxes=row.querySelectorAll('.checkbox-item').length;
 cards.forEach(function(c,i){var r=R(c), t=c.querySelector('.ks-pdp-card-title'), p=c.querySelector('.price-text'), im=c.querySelector('.image');
  if(r.left<rr.left-0.5||r.right>rr.right+0.5) res.bad.push('card'+i+':outside');
  if(!t||R(t).height<10||!p||R(p).height<10) res.bad.push('card'+i+':empty');
  var col=getComputedStyle(t).color; if(col!=='rgb(31, 41, 51)') res.bad.push('card'+i+':color '+col);
  if(innerWidth<1280){var lh=parseFloat(getComputedStyle(t).lineHeight); if(R(t).height>2*lh+1) res.bad.push('card'+i+':title'+Math.round(R(t).height)); if(Math.round(R(im).width)!==72||Math.round(R(im).height)!==72) res.bad.push('card'+i+':img'+Math.round(R(im).width)+'x'+Math.round(R(im).height));
   [].slice.call(c.querySelectorAll('.box-name > *')).forEach(function(e,j){if(e.scrollWidth>e.clientWidth+1&&!e.classList.contains('ks-pdp-card-title')&&!e.classList.contains('ks-card-category')) res.bad.push('card'+i+':clip'+j);});}
 });
 var plus=[].slice.call(row.querySelectorAll(':scope > .icon')); res.plusHidden=plus.every(function(e){return e.getAttribute('aria-hidden')==='true';});
 if(innerWidth<1280&&plus.some(function(e){return R(e).height>0;})) res.bad.push('plus:visible');
 var bt=document.getElementById('MainContent_btnBundleAddToCart'); res.btnText=bt?bt.textContent.replace(/\s+/g,' ').trim():'';
 res.btnLabel=bt?bt.getAttribute('aria-label'):'';
 if(!bt){res.bad.push('nobutton');} else {
  var last=cards[cards.length-1]; if(innerWidth<1280&&R(bt).top<R(last).bottom-0.5) res.bad.push('button:notbelow');
  if(R(bt).width<44||R(bt).height<44) res.bad.push('button:small');
  if(R(bt).left<rr.left-0.5||R(bt).right>rr.right+0.5) res.bad.push('button:outside');
  bt.scrollIntoView({block:'center',behavior:'instant'}); var b=R(bt), e=document.elementFromPoint(b.left+b.width/2,b.top+b.height/2); if(!e||!(e===bt||bt.contains(e))) res.bad.push('button:covered '+(e?e.className:''));
 }
 res.height=Math.round(R(document.getElementById('prd-usually')).height);
 }
 var d=document.querySelector('#prd-des .ks-product-description'); if(d){res.desDisplay=getComputedStyle(d).display; var tw=document.createTreeWalker(d,NodeFilter.SHOW_TEXT,{acceptNode:function(n){return /\S/.test(n.nodeValue)?1:3;}}),tn=tw.nextNode(); if(tn){var rg=document.createRange(); rg.selectNodeContents(tn); res.desLeft=Math.round(rg.getClientRects()[0].left-R(d).left-parseFloat(getComputedStyle(d).paddingLeft));} else {res.desLeft=0;}}
 var w=document.querySelector('.ks-review-widget'), s=w&&w.querySelector('.tab-rating-wrap'), det=w&&w.querySelector('details.ks-review-form-details'), sm=det&&det.querySelector('summary');
 res.empty=!!(w&&w.classList.contains('ks-review-widget--empty')); res.summaryVisible=!!(s&&R(s).height>0); res.items=w?w.querySelectorAll('.ks-review-item').length:0;
 res.formOpen=!!(det&&det.open); res.toggle=sm?Math.round(R(sm).width)+'x'+Math.round(R(sm).height):'none';
 var dd=document.getElementById('MainContent_ddlReviewRating'); res.rating=dd?dd.value:'none';
 res.overflowX=document.documentElement.scrollWidth>innerWidth+1;
 return JSON.stringify(res);
})()
'@
    $openReviews = "(function(){var s=document.getElementById('prd-review');var b=s&&s.querySelector('.ks-pdp-section__title button');if(b&&b.getAttribute('aria-expanded')==='false'){b.click();}return 1})()"
    $runs = @(@(320, 700, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $true), @(1024, 800, $false), @(1280, 900, $false), @(1440, 900, $false))
    foreach ($s in $runs) {
        $w = $s[0]
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            foreach ($p in @(@('e', $EmptyReviewsProductId), @('r', $WithReviewsProductId))) {
                Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $p[1]) | Out-Null
                Start-Sleep -Seconds 2
                $null = Invoke-KsJs $b "(function(){document.querySelectorAll('.wow').forEach(function(e){e.style.visibility='visible';e.style.animation='none';e.classList.remove('wow')});return 1})()"
                $null = Invoke-KsJs $b $openReviews; Start-Sleep -Milliseconds 400
                $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                $tag = "L$w-$($p[0])"
                Check (-not $m.overflowX) "$tag nessuno scorrimento orizzontale della pagina"
                if ($p[0] -eq 'e') {
                    # Il gruppo si prova sull'articolo con gruppo acquistabile; quello con recensioni (LAB: 20206) non e disponibile e dal
                    # 05/12/2026 non ha la sezione (PDP-BUNDLE-TOTAL-1A, provato da Tools/Test-PdpBundleTotal.ps1).
                    Check (-not $m.nobundle -and $m.bad.Count -eq 0 -and $m.cards -eq 4 -and $m.boxes -eq 0 -and $m.plusHidden) ("$tag gruppo: righe intere, titolo quasi nero, pulsante raggiungibile " + ($m.bad -join ' '))
                    Check ($m.btnText -eq 'Acquista tutti' -and $m.btnLabel -eq $buttonLabel) ("$tag pulsante " + $m.btnText + ' / ' + $m.btnLabel)
                    Check (-not $m.scroll) "$tag gruppo senza scorrimento orizzontale"
                    if ($w -lt 1440) {
                        Check ($m.display -eq 'grid') ("$tag gruppo in elenco " + $m.display + ' alto ' + $m.height)
                    } else {
                        Check ($m.display -eq 'flex') ("$tag gruppo in riga come prima " + $m.display + ' alto ' + $m.height)
                    }
                }
                if ($w -ge 1440) {
                    Check ($m.desDisplay -eq 'block' -and $m.desLeft -le 32) ("$tag descrizione dal bordo sinistro " + $m.desDisplay + ' ' + $m.desLeft)
                }
                if ($p[0] -eq 'e') {
                    Check ($m.empty -and -not $m.summaryVisible -and $m.items -eq 0) "$tag zero recensioni: riassunto vuoto nascosto"
                } else {
                    Check (-not $m.empty -and $m.summaryVisible -and $m.items -ge 1) "$tag con recensioni: riassunto visibile"
                }
                $tg = $m.toggle -split 'x'
                Check (-not $m.formOpen -and $m.toggle -ne 'none' -and [int]$tg[0] -ge 44 -and [int]$tg[1] -ge 44 -and $m.rating -eq '') ("$tag modulo chiuso, pulsante " + $m.toggle + ', valutazione "' + $m.rating + '"')
            }
            if ($w -eq 390) {
                # Invio senza valutazione: rifiutato dal server prima di ogni scrittura; modulo riaperto e nome conservato.
                Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $EmptyReviewsProductId) | Out-Null
                Start-Sleep -Seconds 2
                $null = Invoke-KsJs $b "(function(){var d=document.querySelector('details.ks-review-form-details');d.open=true;document.getElementById('MainContent_ddlReviewRating').value='';document.getElementById('MainContent_txtReviewName').value='Prova 2C';document.getElementById('MainContent_btnReviewSubmit').click();return 1})()"
                Start-Sleep -Seconds 4
                $r = ([string](Invoke-KsJs $b "(function(){var d=document.querySelector('details.ks-review-form-details'),m=document.querySelector('.ks-review-message');return JSON.stringify({open:!!(d&&d.open),msg:m?m.textContent.replace(/\s+/g,' ').trim():'',inside:!!(d&&m&&d.contains(m)),name:document.getElementById('MainContent_txtReviewName').value})})()")) | ConvertFrom-Json
                Check ($r.open -and $r.msg -like '*Seleziona una valutazione valida.*' -and -not $r.inside -and $r.name -eq 'Prova 2C') ("L390 invio senza valutazione: messaggio, modulo aperto, nome conservato " + ($r | ConvertTo-Json -Compress))
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'PDP_UX_2C_PASS'
