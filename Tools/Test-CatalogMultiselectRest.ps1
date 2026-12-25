[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 px, carrello ospite nuovo).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$Page = 'articoli.aspx?st=11&disponibile=1'
)

# CATALOG-MULTISELECT-REST-1A - catalogo, "Aggiungi selezionati" dopo un doppio clic e con la lista vuota (07/12/2026).
# Prima (LAB, stable 3fbfdba0): con due clic a 100-300 ms il secondo POST aveva delta 0 (obiettivo meno carrello), usciva senza
# redirect e la pagina ridisegnata conservava l'id gia "completed": ogni aggiunta successiva da quella pagina finiva in Collision
# ("Non e stato possibile aggiornare il carrello. Riprova.") o in Completed ("Carrello gia aggiornato.", nulla aggiunto) per 15
# minuti. Con la lista vuota al ridisegno il pannello si nascondeva e con lui il messaggio. Ora Page_PreRender rinnova l'id solo se
# e "completed" (lettura pura del registro in sessione) e il pannello resta visibile con il solo messaggio.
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
function Get-Block([string]$text, [string]$header, [string]$end) {
    $i = $text.IndexOf($header)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}

# ---- Controlli di sorgente ----
$renew = @'
        If CartMutationIdempotencyService.IsCompletedIntent(HttpContext.Current, hfCartMutationRequestId.Value) Then
            hfCartMutationRequestId.Value = CartMutationIdempotencyService.CreateRequestId()
        End If
'@ -replace "`r`n", "`n"
$footer = @'
        Dim hasItems As Boolean = (Me.lvProdotti.Items.Count > 0)
        If Me.ksMultiFooter IsNot Nothing Then Me.ksMultiFooter.Visible = (hasItems OrElse multiSelectFeedbackShown) AndAlso Not CatalogPricesReserved
        If Me.phMultiFooterIntro IsNot Nothing Then Me.phMultiFooterIntro.Visible = hasItems
        If Me.btnAggiungiSelezionati IsNot Nothing Then Me.btnAggiungiSelezionati.Visible = hasItems
'@ -replace "`r`n", "`n"
function Test-Source([string]$vb, [string]$aspx, [string]$svc) {
    $errors = New-Object System.Collections.Generic.List[string]
    # S01: lettura pura dello stato.
    $fn = Get-Block $svc '    Public Shared Function IsCompletedIntent(' "`n    End Function"
    if ($fn -eq '') { $errors.Add('S01 IsCompletedIntent assente') } else {
        foreach ($s in @('NormalizeRequestId(requestId, normalized)', 'GetRegistry(context.Session, False)', 'String.Equals(existing.State, "completed", StringComparison.Ordinal)')) {
            if (-not $fn.Contains($s)) { $errors.Add('S01 senza ' + $s) }
        }
        foreach ($s in @('IsUsableContext', 'Prune(', 'GetRegistry(context.Session, True)', '.Remove(', 'SetState(', 'session(RegistrySessionKey) =', 'context.Session(RegistrySessionKey) =')) {
            if ($fn.Contains($s)) { $errors.Add('S01 non di sola lettura: ' + $s) }
        }
    }
    # S02: rinnovo in Page_PreRender, prima di tutto, una volta sola.
    $pre = Get-Block $vb '    Protected Sub Page_PreRender(' "`n    End Sub"
    if (-not $pre.Contains($renew)) { $errors.Add('S02 rinnovo assente in Page_PreRender') }
    elseif ($pre.IndexOf($renew) -gt $pre.IndexOf('EnsureCatalogPriceDisplayContext')) { $errors.Add('S02 rinnovo dopo il controllo del prezzo') }
    if ([regex]::Matches($vb, 'hfCartMutationRequestId\.Value = ').Count -ne 3) { $errors.Add('S02 id scritto altrove') }
    if ([regex]::Matches($vb, 'IsCompletedIntent\(').Count -ne 1) { $errors.Add('S02 IsCompletedIntent chiamato altrove') }
    $reg = Get-Block $vb '    Private Function RegisterCatalogCartIntent(' "`n    End Function"
    if ($reg.Contains('hfCartMutationRequestId') -or $reg.Contains('CreateRequestId')) { $errors.Add('S02 rinnovo nel registro') }
    # S03: pannello con il solo messaggio quando la lista e vuota.
    if (-not $vb.Contains($footer)) { $errors.Add('S03 visibilita del pannello') }
    if ($vb.Contains('lblMultiSelectFeedback.Visible OrElse') -or $vb.Contains('OrElse Me.lblMultiSelectFeedback.Visible') -or $vb.Contains('OrElse lblMultiSelectFeedback.Visible')) { $errors.Add('S03 pannello legato a Visible del figlio') }
    $show = Get-Block $vb '    Private Sub ShowMultiSelectFeedback(' "`n    End Sub"
    if (-not $show.Contains('multiSelectFeedbackShown = True')) { $errors.Add('S03 flag non impostato') }
    $panel = Get-Block $aspx '<asp:Panel ID="ksMultiFooter"' '</asp:Panel>'
    $ph = Get-Block $panel '<asp:PlaceHolder ID="phMultiFooterIntro" runat="server">' '</asp:PlaceHolder>'
    if ($ph -eq '' -or -not $ph.Contains('ks-multi-footer__title') -or -not $ph.Contains('ks-multi-footer__steps')) { $errors.Add('S03 istruzioni fuori dal PlaceHolder') }
    if ($ph.Contains('lblMultiSelectFeedback')) { $errors.Add('S03 etichetta dentro il PlaceHolder') }
    if (-not $panel.Contains('<asp:Label ID="lblMultiSelectFeedback" runat="server" CssClass="ks-multi-footer__feedback" Visible="false" EnableViewState="false" />')) { $errors.Add('S03 etichetta con ViewState') }
    return $errors
}

$vb = Read-Repo 'articoli.aspx.vb'
$aspx = Read-Repo 'articoli.aspx'
$svc = Read-Repo 'App_Code/CartMutationIdempotencyService.vb'
$e = @(Test-Source $vb $aspx $svc)
foreach ($x in $e) { Write-Output ('  ' + $x) }
Check ($e.Count -eq 0) 'S01-S03 sorgente'

if ($e.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 senza rinnovo' = { param($v, $a, $s) @((Mutate $v $renew '' 'M01'), $a, $s) }
        'M02 rinnovo anche di indeterminate' = { param($v, $a, $s) @($v, $a, (Mutate $s 'String.Equals(existing.State, "completed", StringComparison.Ordinal)' '(existing.State = "completed" OrElse existing.State = "indeterminate")' 'M02')) }
        'M03 lettura dal proprietario del carrello' = { param($v, $a, $s) @($v, $a, (Mutate $s '        If context Is Nothing OrElse context.Session Is Nothing OrElse Not NormalizeRequestId(requestId, normalized) Then Return False' '        If Not IsUsableContext(context) OrElse Not NormalizeRequestId(requestId, normalized) Then Return False' 'M03')) }
        'M04 lettura che crea il registro' = { param($v, $a, $s) @($v, $a, (Mutate $s 'GetRegistry(context.Session, False)' 'GetRegistry(context.Session, True)' 'M04')) }
        'M05 pannello dal Visible del figlio' = { param($v, $a, $s) @((Mutate $v 'hasItems OrElse multiSelectFeedbackShown' 'hasItems OrElse Me.lblMultiSelectFeedback.Visible' 'M05'), $a, $s) }
        'M06 pulsante senza risultati' = { param($v, $a, $s) @((Mutate $v "        If Me.btnAggiungiSelezionati IsNot Nothing Then Me.btnAggiungiSelezionati.Visible = hasItems`n" '' 'M06'), $a, $s) }
        'M07 etichetta con ViewState' = { param($v, $a, $s) @($v, (Mutate $a ' Visible="false" EnableViewState="false" />' ' Visible="false" />' 'M07'), $s) }
        'M08 rinnovo dopo il prezzo' = { param($v, $a, $s) @((Mutate $v ($renew + "`n        If Not EnsureCatalogPriceDisplayContext() Then Return`n") ("`n        If Not EnsureCatalogPriceDisplayContext() Then Return`n" + $renew + "`n") 'M08'), $a, $s) }
    }
    foreach ($name in $mutants.Keys) {
        $m = & $mutants[$name] $vb $aspx $svc
        Check (@(Test-Source $m[0] $m[1] $m[2]).Count -gt 0) ('mutante respinto: ' + $name)
    }
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $url = $BaseUrl + $Page
    $rowsJs = "(function(){return [].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled}).slice(0,2).map(function(c){return document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','hfID')).value}).join(',')})()"
    $cartJs = "[].slice.call(document.querySelectorAll('#ksMiniCartCanvas [data-ks-mini-quantity]')).map(function(e){return e.getAttribute('data-ks-id')+'x'+e.getAttribute('data-ks-quantity')}).sort().join(',')"
    function Find-Row([string]$id) { return "(function(){var c=[].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','hfID')).value==='" + $id + "'})[0];" }
    function Tick($b, [string]$id) { $null = Invoke-KsJs $b ((Find-Row $id) + "if(!c.checked)c.click();return 1})()") }
    function Feedback($b) { return [string](Invoke-KsJs $b "((document.getElementById('MainContent_lblMultiSelectFeedback')||{}).textContent||'').trim()") }
    function ReqId($b) { return [string](Invoke-KsJs $b "(document.getElementById('MainContent_hfCartMutationRequestId')||{}).value") }
    function Settle($b) { Start-Sleep -Milliseconds 2000; Wait-KsLoad $b; Start-Sleep -Milliseconds 800 }
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 1200
        $ids = @(([string](Invoke-KsJs $b $rowsJs)).Split(','))
        Check ($ids.Count -eq 2) ('LAB due righe acquistabili ' + ($ids -join ','))
        if ($ids.Count -eq 2) {
            $id0 = ReqId $b
            # L01 doppio clic: due clic a 150 ms (il secondo POST parte prima del redirect del primo); si salvano i byte del primo.
            Tick $b $ids[0]
            $null = Invoke-KsJs $b "(function(){var btn=document.getElementById('MainContent_btnAggiungiSelezionati');var p=new URLSearchParams();new FormData(btn.form,btn).forEach(function(v,k){if(typeof v==='string')p.append(k,v)});sessionStorage.setItem('ks_first',p.toString());btn.click();setTimeout(function(){btn.click()},150);return 1})()"
            Settle $b
            $cart1 = [string](Invoke-KsJs $b $cartJs); $id1 = ReqId $b
            Check ($cart1 -eq ($ids[0] + 'x1')) ("LAB L01 doppio clic aggiunge una volta '" + $cart1 + "'")
            $fb1 = Feedback $b
            Check ($fb1 -like '*presenti nel carrello*') ("LAB L01b il secondo POST e arrivato '" + $fb1 + "'")
            Check ($id1 -match '^[0-9a-f]{32}$' -and $id1 -ne $id0) ("LAB L02 id rinnovato dopo il doppio clic ($id0 -> $id1)")
            # L03 seconda aggiunta voluta dalla stessa pagina.
            Tick $b $ids[1]
            $null = Invoke-KsJs $b "(function(){var btn=document.getElementById('MainContent_btnAggiungiSelezionati');btn.form.requestSubmit(btn);return 1})()"
            Settle $b
            $cart2 = [string](Invoke-KsJs $b $cartJs); $fb2 = Feedback $b
            $want = (@(($ids[0] + 'x1'), ($ids[1] + 'x1')) | Sort-Object) -join ','
            Check ($cart2 -eq $want -and -not ($fb2 -like '*Riprova*')) ("LAB L03 seconda aggiunta riuscita '" + $cart2 + "' '" + $fb2 + "'")
            # L04 reinvio NON vuoto: A portato a 2 con un'aggiunta nuova, poi i byte del primo POST (A=1, id vecchio) darebbero -1.
            $null = Invoke-KsJs $b ((Find-Row $ids[0]) + "if(!c.checked)c.click();var q=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));q.value='2';return 1})()")
            $null = Invoke-KsJs $b "(function(){var btn=document.getElementById('MainContent_btnAggiungiSelezionati');btn.form.requestSubmit(btn);return 1})()"
            Settle $b
            $want = (@(($ids[0] + 'x2'), ($ids[1] + 'x1')) | Sort-Object) -join ','
            Check (([string](Invoke-KsJs $b $cartJs)) -eq $want) ("LAB L04 A portato a 2 '" + [string](Invoke-KsJs $b $cartJs) + "'")
            $r = [string](Invoke-KsJs $b ("fetch(location.href,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:sessionStorage.getItem('ks_first'),redirect:'manual',credentials:'same-origin'}).then(function(r){return r.type+':'+r.status})"))
            Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 800
            $cart3 = [string](Invoke-KsJs $b $cartJs)
            Check ($cart3 -eq $want) ("LAB L05 reinvio del primo POST senza effetto '" + $cart3 + "' (" + $r + ')')
            # L05 lista vuota al ridisegno: stessi byte del modulo inviati a una ricerca senza risultati, il messaggio c'e.
            $res = [string](Invoke-KsJs $b ("(function(){var c=[].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled})[0];if(!c.checked)c.click();document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita')).value='9999';var btn=document.getElementById('MainContent_btnAggiungiSelezionati');var p=new URLSearchParams();new FormData(btn.form,btn).forEach(function(v,k){if(typeof v==='string')p.append(k,v)});return fetch('articoli.aspx?q=zzqqxxnotfound&disponibile=1',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:p.toString(),redirect:'manual',credentials:'same-origin'}).then(function(r){return r.text().then(function(t){var d=new DOMParser().parseFromString(t,'text/html');var l=d.getElementById('MainContent_lblMultiSelectFeedback');var btn2=d.getElementById('MainContent_btnAggiungiSelezionati');return r.status+'|'+(t.indexOf('Non abbiamo trovato prodotti')>=0)+'|'+(l?l.textContent.trim():'')+'|'+(btn2?'btn':'nobtn')})})})()"))
            $parts = $res.Split('|')
            Check ($parts.Count -eq 4 -and $parts[0] -eq '200' -and $parts[1] -eq 'true' -and $parts[2].Length -gt 0 -and $parts[3] -eq 'nobtn') ("LAB L06 messaggio visibile con lista vuota '" + $res + "'")
            Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 800
            Check (([string](Invoke-KsJs $b $cartJs)) -eq $want) 'LAB L07 carrello invariato dopo il POST a lista vuota'
        }
    } finally { Stop-KsBrowser $b }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'ALL PASS'
