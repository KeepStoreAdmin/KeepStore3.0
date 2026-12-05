[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB (carrello anonimo di prova con articoli del LAB, svuotato alla fine).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # 13735 ha la spedizione gratis attiva (Repeater gvArticoliGratis), 13473 ha le virgolette, 14554 l'apostrofo.
    [string[]]$LabArticles = @('13735', '13473', '14554')
)

# CART-REMOVE-NAMES-1A - nel carrello completo ogni controllo di riga dice il prodotto (05/12/2026).
# carrello.aspx.vb BuildCartRowLabel = azione + descrizione (+ variante), ripiego sul testo di prima; testo grezzo sui
# controlli server (TextBox, Button: li codifica il controllo), codificato a mano sull'HTML letterale ("Rimuovi", "-", "+").
# Parte sorgente: funzione compilata con casi esatti, binding contati nei due Repeater, 5 mutazioni. Parte -Lab: nomi
# dall'albero di accessibilita del browser per righe dei due Repeater, anche senza script dopo il postback di "Aggiorna".
# Solo ASCII (PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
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
function Count([string]$text, [string]$needle) { return ([regex]::Matches($text, [regex]::Escape($needle))).Count }
$a = [string][char]0x00E0

# Funzione pura compilata da sola (una classe nuova per ogni variante del testo).
$script:compileIndex = 0
function Get-LabelFunction([string]$vb) {
    $f1 = Get-Block $vb '    Public Shared Function BuildCartRowLabel(' "`n    End Function"
    $f2 = Get-Block $vb '    Private Shared Function CompactCartLabelPart(' "`n    End Function"
    if ($f1 -eq '' -or $f2 -eq '') { return $null }
    $script:compileIndex++
    $name = 'KsCartRowLabelProbe' + $script:compileIndex
    $src = "Imports System`nImports System.Text.RegularExpressions`nPublic Class " + $name + "`n" + $f1 + "`n" + $f2 + "`nEnd Class`n"
    try { Add-Type -TypeDefinition $src -Language VisualBasic | Out-Null } catch { return $null }
    return $name
}
function Test-Function([string]$vb) {
    $type = Get-LabelFunction $vb
    if ($null -eq $type) { return $false }
    $t = [type]$type
    $q = 'Quantit' + $a + ' di'
    $cases = @(
        @('Rimuovi', 'NOTEBOOK X1', $null, $null, 'Rimuovi articolo', 'Rimuovi NOTEBOOK X1'),
        @('Rimuovi', "  CAVO   HDMI`t2M  ", [DBNull]::Value, '', 'Rimuovi articolo', 'Rimuovi CAVO HDMI 2M'),
        @('Rimuovi', 'A & B "C" D''E <F> &amp;', $null, $null, 'Rimuovi articolo', 'Rimuovi A & B "C" D''E <F> &amp;'),
        @('Rimuovi', 'MAGLIA', 'XL', 'ROSSO', 'Rimuovi articolo', 'Rimuovi MAGLIA, XL ROSSO'),
        @('Rimuovi', 'MAGLIA', ' ', 'BLU ', 'Rimuovi articolo', 'Rimuovi MAGLIA, BLU'),
        @('Rimuovi', '', $null, $null, 'Rimuovi articolo', 'Rimuovi articolo'),
        @('Rimuovi', $null, $null, $null, 'Rimuovi articolo', 'Rimuovi articolo'),
        @('Rimuovi', [DBNull]::Value, 'M', $null, 'Rimuovi articolo', 'Rimuovi articolo, M'),
        @($q, 'SSD 1TB', $null, $null, ('Quantit' + $a + ' articolo'), ($q + ' SSD 1TB'))
    )
    foreach ($c in $cases) {
        $got = $t::BuildCartRowLabel($c[0], $c[1], $c[2], $c[3], $c[4])
        if ($got -cne $c[5]) { return $false }
    }
    return $true
}
function Get-Repeaters([string]$aspx) {
    $free = Get-Block $aspx '<asp:Repeater ID="gvArticoliGratis"' '</asp:Repeater>'
    $std = Get-Block $aspx '<asp:Repeater ID="Repeater1"' '</asp:Repeater>'
    return @($free, $std)
}
function Test-Markup([string]$aspx) {
    $reps = Get-Repeaters $aspx
    if ($reps[0] -eq '' -or $reps[1] -eq '') { return $false }
    foreach ($r in $reps) {
        $remove = '"Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo")'
        $ok = (Count $r ('title=''<%# CartRowLabelAttr(' + $remove + ' %>''')) -eq 1 -and
            (Count $r ('aria-label=''<%# CartRowLabelAttr(' + $remove + ' %>''')) -eq 1 -and
            (Count $r ('<span class="visually-hidden"><%# CartRowLabelText(' + $remove + ' %></span>')) -eq 1 -and
            (Count $r ('aria-label=''<%# CartRowLabelAttr("Diminuisci quantit' + $a + ' di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Diminuisci quantit' + $a + '") %>''')) -eq 1 -and
            (Count $r ('aria-label=''<%# CartRowLabelAttr("Aumenta quantit' + $a + ' di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Aumenta quantit' + $a + '") %>''')) -eq 1 -and
            (Count $r ('aria-label=''<%# BuildCartRowLabel("Quantit' + $a + ' di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Quantit' + $a + ' articolo") %>''')) -eq 1 -and
            (Count $r ('aria-label=''<%# BuildCartRowLabel("Aggiorna quantit' + $a + ' di", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Aggiorna quantit' + $a + '") %>''')) -eq 1 -and
            (Count $r 'title="Rimuovi articolo"') -eq 0 -and (Count $r '>Rimuovi articolo</span>') -eq 0 -and (Count $r ('aria-label="Quantit' + $a + ' articolo"')) -eq 0 -and
            (Count $r '<%#: BuildCartRowLabel') -eq 0 -and (Count $r '<%#: CartRowLabel') -eq 0
        if (-not $ok) { return $false }
    }
    return $true
}
function Test-Wrappers([string]$vb) {
    $attr = Get-Block $vb '    Public Function CartRowLabelAttr(' "`n    End Function"
    $text = Get-Block $vb '    Public Function CartRowLabelText(' "`n    End Function"
    return ($attr.Contains('HttpUtility.HtmlAttributeEncode(BuildCartRowLabel(') -and $text.Contains('HttpUtility.HtmlEncode(BuildCartRowLabel('))
}

$vb = Read-Repo 'carrello.aspx.vb'
$aspx = Read-Repo 'carrello.aspx'
Check (Test-Function $vb) 'S01 BuildCartRowLabel: azione + descrizione (+ variante), spazi compressi, ripiego'
Check (Test-Wrappers $vb) 'S02 involucri codificati per l''HTML letterale'
Check (Test-Markup $aspx) 'S03 cinque controlli con il prodotto in entrambi i Repeater, grezzo sui controlli server'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    $freeOld = (Get-Repeaters $aspx)[0]
    $removeBinding = '<span class="visually-hidden"><%# CartRowLabelText("Rimuovi", Eval("Descrizione1"), Eval("taglia"), Eval("colore"), "Rimuovi articolo") %></span>'
    Detected (Test-Markup ($aspx.Replace($freeOld, $freeOld.Replace($removeBinding, '<span class="visually-hidden">Rimuovi articolo</span>')))) 'M01 Rimuovi fisso nel Repeater gratis'
    Detected (Test-Markup (Mutate $aspx ('aria-label=''<%# BuildCartRowLabel("Quantit' + $a + ' di"') ('aria-label=''<%#: BuildCartRowLabel("Quantit' + $a + ' di"') 'M02')) 'M02 doppia codifica sul campo'
    Detected (Test-Function (Mutate $vb 'Dim label As String = If(name.Length = 0, fallback, action & " " & name)' 'Dim label As String = action & " " & name' 'M03')) 'M03 descrizione vuota senza ripiego'
    Detected (Test-Function (Mutate $vb 'Return If(variantText.Length = 0, label, label & ", " & variantText)' 'Return label' 'M04')) 'M04 variante ignorata'
    Detected (Test-Markup (Mutate $aspx ('BuildCartRowLabel("Aggiorna quantit' + $a + ' di"') ('BuildCartRowLabel("Quantit' + $a + ' di"') 'M05')) 'M05 Aggiorna senza il testo visibile nel nome'
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Wait-NewPage($b) {
        for ($i = 0; $i -lt 80; $i++) {
            Start-Sleep -Milliseconds 250
            try { if ([string](Invoke-KsJs $b "(window.__ksMark?'old':document.readyState)") -eq 'complete') { Start-Sleep -Milliseconds 800; return } } catch { }
        }
        throw 'TIMEOUT_NEW_PAGE'
    }
    function Clear-Cart($b) {
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Milliseconds 1500
        $null = Invoke-KsJs $b "(function(){var b=[].slice.call(document.querySelectorAll('button[name=ksCartAction]')).filter(function(x){return /Svuota/.test(x.textContent)})[0];if(b&&!b.disabled){b.click();return 1}return 0})()"
        Start-Sleep -Seconds 3
    }
    function Add-Pdp($b, [string]$id) {
        Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $id + '&TCid=-1') | Out-Null; Start-Sleep -Milliseconds 1500
        $r = [string](Invoke-KsJs $b "(function(){var b=document.getElementById('MainContent_btnAddToCart');if(!b)return 'nobutton';window.__ksMark=1;document.getElementById('MainContent_txtQty').value='1';b.click();return 'ok'})()")
        if ($r -ne 'ok') { throw ('PDP_NOT_PURCHASABLE ' + $id + ' ' + $r) }
        Wait-NewPage $b
    }
    # Righe del carrello: Repeater (dal name del campo), descrizione (alt della foto), variante, nomi del DOM.
    $rowsJs = @'
JSON.stringify([].slice.call(document.querySelectorAll('tr.tf-cart-item')).map(function(r){ var q=r.querySelector('.quantity-product'), v=r.querySelector('.variant-box .body-text-3:last-child');
 return { id:r.getAttribute('data-ks-article-id'), rep:/gvArticoliGratis/.test(q.name)?'free':(/Repeater1/.test(q.name)?'std':'?'), descr:(r.querySelector('.img-box img')||{}).alt||'',
  variant:(r.querySelector('.variant-box')&&r.querySelector('.variant-box').style.display!=='none'&&v)?v.textContent:'',
  removeTitle:r.querySelector('.ks-cart-remove-button').title, removeText:r.querySelector('.ks-cart-remove-button .visually-hidden').textContent }; }))
'@
    # Nomi calcolati dal browser (albero di accessibilita) cercati solo dentro la tabella del carrello: il carrello
    # laterale della stessa pagina ha gia i suoi nomi e non deve far passare la prova.
    function Get-TableAxNames($b) {
        $doc = Invoke-KsCdp $b 'DOM.getDocument' @{ depth = 0 }
        $list = Invoke-KsCdp $b 'DOM.querySelectorAll' @{ nodeId = $doc['root']['nodeId']; selector = '.tf-table-page-cart button, .tf-table-page-cart input.quantity-product, .tf-table-page-cart input.ks-cart-qty-fallback' }
        $names = New-Object 'System.Collections.Generic.List[string]'
        foreach ($id in $list['nodeIds']) {
            $ax = Invoke-KsCdp $b 'Accessibility.getPartialAXTree' @{ nodeId = $id; fetchRelatives = $false }
            foreach ($n in $ax['nodes']) {
                if ($n.ContainsKey('ignored') -and $n['ignored']) { continue }
                if (-not $n.ContainsKey('role') -or -not $n.ContainsKey('name') -or -not $n['name'].ContainsKey('value')) { continue }
                $role = ([string]$n['role']['value']).Replace('spinbutton', 'textbox')
                $names.Add($role + '|' + ([regex]::Replace([string]$n['name']['value'], '\s+', ' ').Trim()))
            }
        }
        return ,$names
    }
    function Ax-Count($names, [string]$role, [string]$name) { return @($names | Where-Object { $_ -ceq ($role + '|' + $name) }).Count }
    function Check-Page($b, [string]$tag, [int]$expectedRows) {
        $rows = @(([string](Invoke-KsJs $b $rowsJs) | ConvertFrom-Json) | ForEach-Object { $_ })
        $ax = Get-TableAxNames $b
        Check ($rows.Count -eq $expectedRows) ($tag + ' righe ' + $rows.Count)
        Check (@($rows | Where-Object { $_.rep -eq 'free' }).Count -ge 1 -and @($rows | Where-Object { $_.rep -eq 'std' }).Count -ge 1) ($tag + ' righe di entrambi i Repeater')
        foreach ($r in $rows) {
            $x = [regex]::Replace([string]$r.descr, '\s+', ' ').Trim()
            $v = [regex]::Replace([string]$r.variant, '\s+', ' ').Trim()
            if ($v -ne '') { $x = $x + ', ' + $v }
            $expected = @(('button|Rimuovi ' + $x), ('button|Diminuisci quantit' + $a + ' di ' + $x), ('button|Aumenta quantit' + $a + ' di ' + $x), ('textbox|Quantit' + $a + ' di ' + $x))
            foreach ($e in $expected) { $p = $e.Split('|'); Check ((Ax-Count $ax $p[0] $p[1]) -eq 1) ($tag + ' ' + $r.id + ' (' + $r.rep + ') nome assente: ' + $e) }
            Check ($r.removeTitle -ceq ('Rimuovi ' + $x) -and $r.removeText -ceq ('Rimuovi ' + $x)) ($tag + ' ' + $r.id + ' title e testo di Rimuovi uguali al nome')
        }
        Check ((Ax-Count $ax 'button' 'Rimuovi articolo') -eq 0 -and (Ax-Count $ax 'textbox' ('Quantit' + $a + ' articolo')) -eq 0 -and (Ax-Count $ax 'button' ('Diminuisci quantit' + $a)) -eq 0) ($tag + ' nessun nome generico')
        return $rows
    }

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        $null = Invoke-KsCdp $b 'Accessibility.enable' @{}
        Clear-Cart $b
        foreach ($id in $LabArticles) { Add-Pdp $b $id }
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Seconds 2
        $rows = Check-Page $b 'L01 con script' $LabArticles.Count
        $vs = [int](Invoke-KsJs $b "(document.getElementById('__VIEWSTATE')||{value:''}).value.length")
        Write-Output ('VIEWSTATE_CHARS=' + $vs)
        # Senza script: "Aggiorna" e il submit visibile; postback e nomi riletti sulla pagina restituita.
        $null = Invoke-KsCdp $b 'Emulation.setScriptExecutionDisabled' @{ value = $true }
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Seconds 2
        $ax = Get-TableAxNames $b
        $first = $rows[0]
        $x = [regex]::Replace([string]$first.descr, '\s+', ' ').Trim()
        Check ((Ax-Count $ax 'button' ('Aggiorna quantit' + $a + ' di ' + $x)) -eq 1) ('L02 senza script Aggiorna con il prodotto: ' + $x)
        $doc = Invoke-KsCdp $b 'DOM.getDocument' @{ depth = 0 }
        $node = Invoke-KsCdp $b 'DOM.querySelector' @{ nodeId = $doc['root']['nodeId']; selector = ('tr.tf-cart-item[data-ks-article-id="' + $first.id + '"] .quantity-product') }
        # Campo non toccato: il valore mostrato segue l'attributo value (nessuno script della pagina gira).
        $null = Invoke-KsCdp $b 'DOM.setAttributeValue' @{ nodeId = $node['nodeId']; name = 'value'; value = '2' }
        $upd = Invoke-KsCdp $b 'DOM.querySelector' @{ nodeId = $doc['root']['nodeId']; selector = ('tr.tf-cart-item[data-ks-article-id="' + $first.id + '"] .ks-cart-qty-fallback') }
        $box = Invoke-KsCdp $b 'DOM.getBoxModel' @{ nodeId = $upd['nodeId'] }
        $c = $box['model']['content']
        $cx = [int](($c[0] + $c[2]) / 2); $cy = [int](($c[1] + $c[5]) / 2)
        foreach ($t in @('mousePressed', 'mouseReleased')) { $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = $t; x = $cx; y = $cy; button = 'left'; clickCount = 1 } }
        Start-Sleep -Seconds 4
        $null = Invoke-KsCdp $b 'Emulation.setScriptExecutionDisabled' @{ value = $false }
        $q = [string](Invoke-KsJs $b ("(document.querySelector('tr.tf-cart-item[data-ks-article-id=`"" + $first.id + "`"] .quantity-product')||{}).value"))
        Check ($q -eq '2') ('L03 postback di Aggiorna senza script: quantita ' + $q)
        $null = Check-Page $b 'L04 dopo il postback' $LabArticles.Count
    } finally {
        try { $null = Invoke-KsCdp $b 'Emulation.setScriptExecutionDisabled' @{ value = $false } } catch { }
        try { Clear-Cart $b } catch { }
        Stop-KsBrowser $b
    }
}

if ($failures.Count -gt 0) {
    Write-Output ('CART_ROW_NAMES_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('CART_ROW_NAMES_PASS checks=' + $passes)
