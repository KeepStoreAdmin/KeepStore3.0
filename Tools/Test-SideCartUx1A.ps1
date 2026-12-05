[CmdletBinding()]
param(
    # Misura nel browser sul sito del LAB (telefono emulato 320/390/430, tablet 768, desktop 1280), carrello anonimo di prova.
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$CatalogPath = 'articoli.aspx'
)

# SIDECART-UX-1A - carrello laterale (MiniCart) migliorato (04/12/2026).
# Riga articolo compatta (titolo su 2 righe, quantita e costi nella colonna del testo: 259 -> <= 150 px a 390),
# numero di articoli in testata che si aggiorna con l'icona (data-ks-cart-count), frase fissa tolta, dicitura IVA come
# nel carrello completo dentro il contenuto che si ricarica. Server del carrello e quantita (campo + Aggiorna) invariati.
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

# S01 markup: numero in testata con data-ks-cart-count, frase fissa tolta, nota IVA nel contenuto che si ricarica.
function Test-Markup([string]$ascx) {
    $content = Get-Block $ascx '<div class="ks-mini-cart-content">' ''
    $heading = Get-Block $ascx '<div class="ks-mini-cart-heading">' '</div>'
    return ($heading -ne '' -and $content -ne '' -and
            $heading.Contains('<h5 class="title fw-semibold" id="ksMiniCartLabel">Il tuo carrello <span class="ks-mini-cart-count"><span class="visually-hidden">articoli nel carrello: </span><span data-ks-cart-count><asp:Literal ID="litMiniCartCount" runat="server" Text="0" /></span></span></h5>') -and
            -not $ascx.Contains('Rivedi gli articoli prima di continuare.') -and
            $content.Contains('<p class="ks-mini-cart-total-note"><asp:Literal ID="litMiniVatNote" runat="server" /> Spedizione e pagamento nel checkout.</p>'))
}
# S02 code-behind: numero (pezzi troncati come l'icona) e frase IVA come carrello.aspx.vb (1 esclusa, 2 inclusa, Iva_Utente).
function Test-Code([string]$vb) {
    $bind = Get-Block $vb 'Private Sub BindMiniCart()' 'End Sub'
    $note = Get-Block $vb 'Private Function BuildVatNote(' 'End Function'
    return ($bind -ne '' -and $note -ne '' -and
            $bind.Contains('litMiniCartCount.Text = Decimal.Truncate(qty).ToString(CultureInfo.InvariantCulture)') -and
            $bind.Contains('litMiniVatNote.Text = HttpUtility.HtmlEncode(BuildVatNote(_ivaTipo))') -and
            $note.Contains('If ivaTipo = 1 Then Return "Prezzi IVA esclusa."') -and
            $note.Contains('Session("Iva_Utente")') -and
            $note.Contains('Return "Prezzi IVA inclusa (IVA al " & Convert.ToString(ivaUtente) & "%)."') -and
            $note.Contains('Return "Prezzi IVA inclusa."'))
}
# S03 stile: blocco KS-A04-SIDECART-UX-1A in fondo, con la specificita #ksMiniCartCanvas; versione del foglio.
function Test-Style([string]$css, [string]$master) {
    $m = Get-Block $css '/* KS-A04-SIDECART-UX-1A' ''
    return ($m -ne '' -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-product-title {`n    display: -webkit-box;`n    -webkit-box-orient: vertical;`n    -webkit-line-clamp: 2;`n    overflow: hidden;") -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-product-link {`n    grid-row: span 3;") -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-quantity-editor,`n#ksMiniCartCanvas .ks-mini-quantity-readonly {`n    grid-column: 2 / -1;") -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-cart-costs {`n    grid-column: 2 / -1;") -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-cart-costs > div {`n    display: flex;") -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-quantity-editor label {`n    position: absolute;") -and
            $m.Contains("#ksMiniCartCanvas .ks-mini-cart-count {") -and
            $master.Contains('ThemeManager.Asset("css/minicart-ui.css") & "?v=20261205-qty-stepper-1b"'))
}

$ascx = Read-Repo 'Public/ui/controls/MiniCart.ascx'
$vb = Read-Repo 'Public/ui/controls/MiniCart.ascx.vb'
$css = Read-Repo 'Public/assets/keepstore/css/minicart-ui.css'
$master = Read-Repo 'Page.master'
Check (Test-Markup $ascx) 'S01 numero in testata, frase fissa tolta, nota IVA nel contenuto'
Check (Test-Code $vb) 'S02 numero e frase IVA dal server'
Check (Test-Style $css $master) 'S03 riga compatta e versione del foglio'

function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
if ($script:failures -eq 0) {
    Detected (Test-Style (Mutate $css "#ksMiniCartCanvas .ks-mini-cart-costs {`n    grid-column: 2 / -1;" "#ksMiniCartCanvas .ks-mini-cart-costs {`n    grid-column: 1 / -1;" 'M01') $master) 'M01 costi di nuovo a tutta larghezza'
    Detected (Test-Style (Mutate $css "#ksMiniCartCanvas .ks-mini-product-title {`n    display: -webkit-box;" "#ksMiniCartCanvas .ks-mini-product-title {`n    display: block;" 'M02') $master) 'M02 titolo intero su 4 righe'
    Detected (Test-Markup (Mutate $ascx '<span data-ks-cart-count><asp:Literal ID="litMiniCartCount"' '<span><asp:Literal ID="litMiniCartCount"' 'M03')) 'M03 numero che non si aggiorna'
    $moved = (Mutate $ascx '<p class="ks-mini-cart-total-note"><asp:Literal ID="litMiniVatNote" runat="server" /> Spedizione e pagamento nel checkout.</p>' '<p class="ks-mini-cart-total-note">Spedizione e pagamento nel checkout.</p>' 'M04a').Replace('<p class="ks-mini-quantity-status"', '<p><asp:Literal ID="litMiniVatNote" runat="server" /></p><p class="ks-mini-quantity-status"')
    Detected (Test-Markup $moved) 'M04 nota IVA fuori dal contenuto che si ricarica'
    Detected (Test-Code (Mutate $vb 'If ivaTipo = 1 Then Return "Prezzi IVA esclusa."' 'If ivaTipo = 1 Then Return "Prezzi IVA inclusa."' 'M05')) 'M05 dicitura IVA fissa'
    Detected (Test-Style $css (Mutate $master '"?v=20261205-qty-stepper-1b"' '"?v=20261119-compact-1a"' 'M06')) 'M06 versione del foglio invariata'
    Detected (Test-Markup (Mutate $ascx 'id="ksMiniCartLabel">Il tuo carrello <span' 'id="ksMiniCartLabel">Il tuo carrello</h5><p>Rivedi gli articoli prima di continuare.</p><h5 hidden><span' 'M07')) 'M07 frase fissa di nuovo'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $probe = @'
(function(){
 var res={bad:[]}; function R(e){return e.getBoundingClientRect();}
 var c=document.getElementById('ksMiniCartCanvas'); if(!c||!c.classList.contains('show')) return JSON.stringify({bad:['closed']});
 var items=[].slice.call(c.querySelectorAll('.ks-mini-cart-item')); res.items=items.length; res.heights=items.map(function(i){return Math.round(R(i).height);});
 items.forEach(function(it,i){
  var t=it.querySelector('.ks-mini-product-title'), lh=parseFloat(getComputedStyle(t).lineHeight);
  if(R(t).height>2*lh+1) res.bad.push('row'+i+':title'+Math.round(R(t).height));
  if(t.textContent.replace(/\s+/g,' ').trim().length<3) res.bad.push('row'+i+':notitle');
  var q=it.querySelector('[data-ks-mini-quantity-input]'), u=it.querySelector('[data-ks-mini-update]');
  [q,u,it.querySelector('.ks-mini-remove')].forEach(function(e,j){if(e&&e.getClientRects().length&&(R(e).width<43.9||R(e).height<43.9)) res.bad.push('row'+i+':small'+j);});
  [].slice.call(it.querySelectorAll('.ks-mini-cart-costs dd')).forEach(function(d,j){if(R(d).height<10||d.scrollWidth>d.clientWidth+1) res.bad.push('row'+i+':cost'+j);});
  var ir=R(it); [].slice.call(it.children).forEach(function(ch,j){var r=R(ch); if(r.height>0&&(r.right>ir.right+0.5||r.left<ir.left-0.5)) res.bad.push('row'+i+':outside'+j);});
 });
 var f=c.querySelector('.ks-mini-cart-footer'), fr=R(f); if(fr.top<0||fr.bottom>innerHeight+1) res.bad.push('footer');
 var hc=c.querySelector('.ks-mini-cart-count [data-ks-cart-count]'), ic=document.querySelector('.tf-header [data-ks-cart-count], header [data-ks-cart-count]');
 res.count=hc?hc.textContent.trim():'none'; res.icon=ic?ic.textContent.trim():'none';
 var note=c.querySelector('.ks-mini-cart-content .ks-mini-cart-total-note'); res.note=note?note.textContent.replace(/\s+/g,' ').trim():'';
 res.subtitle=c.textContent.indexOf('Rivedi gli articoli')>=0;
 res.overflowX=c.scrollWidth>c.clientWidth+1;
 return JSON.stringify(res);
})()
'@
    $runs = @(@(320, 700, $true), @(390, 844, $true), @(430, 932, $true), @(768, 1024, $true), @(1280, 900, $false))
    foreach ($s in $runs) {
        $w = $s[0]
        $b = if ($s[2]) { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] -Mobile } else { Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $s[0] -Height $s[1] }
        try {
            Open-KsUrl $b ($BaseUrl + $CatalogPath) | Out-Null
            Start-Sleep -Seconds 3
            for ($i = 0; $i -lt 3; $i++) {
                $null = Invoke-KsJs $b "(function(){var c=document.getElementById('ksMiniCartCanvas');if(c&&c.classList.contains('show')){bootstrap.Offcanvas.getOrCreateInstance(c).hide();}var card=document.querySelectorAll('.card-product')[$i];var l=card?[].slice.call(card.querySelectorAll('.js-ks-cart-link')).filter(function(x){return x.offsetParent!==null;})[0]:null;if(l){l.click();}return l?1:0})()"
                Start-Sleep -Seconds 4
                $m = ([string](Invoke-KsJs $b $probe)) | ConvertFrom-Json
                $tag = "L$w-$($i + 1)"
                Check ($m.bad.Count -eq 0 -and $m.items -eq ($i + 1)) ("$tag righe compatte, bersagli, costi e piede visibili " + ($m.bad -join ' ') + ' righe ' + $m.items)
                Check ($m.count -eq $m.icon -and $m.count -eq [string]($i + 1)) ("$tag numero in testata = icona " + $m.count + ' / ' + $m.icon)
                Check ($m.note -like 'Prezzi IVA*Spedizione e pagamento nel checkout.' -and -not $m.subtitle -and -not $m.overflowX) ("$tag nota IVA, niente frase fissa, niente scorrimento: " + $m.note)
                if ($w -eq 390) { Check (@($m.heights | Where-Object { $_ -gt 150 }).Count -eq 0) ("$tag righe <= 150 px (prima 259): " + ($m.heights -join ',')) }
            }
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'SIDECART_UX_1A_PASS'
