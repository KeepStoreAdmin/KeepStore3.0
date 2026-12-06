[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 px, carrello anonimo nuovo per ogni pagina).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string[]]$Pages = @('articoli.aspx?st=11&disponibile=1', 'articoli.aspx?q=cavo&disponibile=1')
)

# CATALOG-MULTISELECT-KEEP-1A - catalogo, "Aggiungi selezionati" dopo un rifiuto (06/12/2026).
# Prima (LAB, stable 79cc48ca): con una quantita oltre la giacenza il lotto era rifiutato e la pagina si ridisegnava con tutte
# le spunte tolte e le quantita a 1; ogni nuovo invio della stessa pagina finiva in "Non e stato possibile aggiornare il
# carrello. Riprova." perche AbandonIntent lasciava nel registro l'intento "pending" con l'impronta del vecchio contenuto e lo
# stesso id (Collision). Ora la selezione inviata si fotografa all'inizio di ProcessSelezioneMultipla e si riapplica alle schede
# (chiave articolo|TCId letta come nel POST); dopo un rifiuto con rollback confermato (Commercial/StockInsufficient, come
# cart_add.aspx) l'intento "pending" si dimentica (ForgetAbandonedIntent); con esito ignoto l'intento diventa indeterminato e la
# selezione non torna. Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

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
function Get-Block([string]$vb, [string]$header, [string]$end = "`n    End Sub") {
    $i = $vb.IndexOf($header)
    if ($i -lt 0) { return '' }
    $j = $vb.IndexOf($end, $i)
    if ($j -lt 0) { return '' }
    return $vb.Substring($i, $j - $i)
}

# ---- Controlli di sorgente ----
function Test-Source([string]$vb, [string]$card, [string]$svc) {
    $errors = New-Object System.Collections.Generic.List[string]
    # S01: fotografia all'inizio dell'evento, chiave come nel POST.
    $multi = Get-Block $vb '    Private Sub ProcessSelezioneMultipla()'
    if (-not $multi.StartsWith("    Private Sub ProcessSelezioneMultipla()`n        CaptureCatalogMultiSelectState()`n")) { $errors.Add('S01 fotografia non per prima') }
    $cap = Get-Block $vb '    Private Sub CaptureCatalogMultiSelectState()'
    foreach ($s in @('Dim articleId As Integer = GetArticoloIdFromContainer(it)', 'BuildCatalogMultiSelectKey(articleId, GetTCIdFromContainer(it))',
                     '(checkBox.Checked OrElse IsPostedCheckboxChecked(checkBox, it))', 'GetPostedListViewControlValue(quantityBox, it, "tbQuantita")',
                     'NormalizeCartQuantity(rawQuantity, 1, 9999)', 'catalogMultiSelectPosted = rows')) {
        if (-not $cap.Contains($s)) { $errors.Add('S01 fotografia senza ' + $s) }
    }
    $key = Get-Block $vb '    Private Shared Function BuildCatalogMultiSelectKey(' "`n    End Function"
    if (-not $key.Contains('If(tcId > 0, tcId, -1)')) { $errors.Add('S01 TCId non canonico') }
    # S02: ripristino nel legame della scheda, DOPO la quantita del carrello, chiave dall'elemento legato (non model.TCId).
    $bind = "        If cartQty > 0D Then card.QuantityText = FormatCatalogCartQuantity(cartQty)`n        ApplyCatalogMultiSelectPostedState(card, dataItem)`n"
    if (-not $vb.Contains($bind)) { $errors.Add('S02 ripristino non subito dopo la quantita del carrello') }
    if ([regex]::Matches($vb, 'ApplyCatalogMultiSelectPostedState\(').Count -ne 2) { $errors.Add('S02 ripristino chiamato altrove') }
    $apply = Get-Block $vb '    Private Sub ApplyCatalogMultiSelectPostedState('
    foreach ($s in @('Dim articleId As Integer = GetArticoloIdFromContainer(dataItem)', 'BuildCatalogMultiSelectKey(articleId, GetTCIdFromContainer(dataItem))',
                     'card.LegacyQuantityOverride = posted.QuantityText', 'card.LegacyMultiSelectChecked = posted.Selected')) {
        if (-not $apply.Contains($s)) { $errors.Add('S02 ripristino senza ' + $s) }
    }
    if ($apply.Contains('model.') -or $apply.Contains('.TCId')) { $errors.Add('S02 chiave dal modello') }
    # Completed: nessun ripristino (due rami).
    $reg = Get-Block $vb '    Private Function RegisterCatalogCartIntent(' "`n    End Function"
    $beg = Get-Block $vb '    Private Function BeginCatalogCartIntent(' "`n    End Function"
    if (-not $reg.Contains("Case CartMutationIntentDecision.Completed`n                catalogMultiSelectPosted = Nothing`n")) { $errors.Add('S02 ripristino dopo Completed (Register)') }
    if (-not $beg.Contains("If decision = CartMutationIntentDecision.Completed Then`n            catalogMultiSelectPosted = Nothing`n")) { $errors.Add('S02 ripristino dopo Completed (Begin)') }
    # S03: ramo del lotto fallito come cart_add.aspx.
    $fail = @'
            If batchResult IsNot Nothing AndAlso Not batchResult.Succeeded AndAlso
               batchResult.Items IsNot Nothing AndAlso batchResult.Items.Count = 0 AndAlso
               (batchResult.FailureKind = CartMutationFailureKind.Commercial OrElse
                batchResult.FailureKind = CartMutationFailureKind.StockInsufficient) Then
                CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
                CartMutationIdempotencyService.ForgetAbandonedIntent(HttpContext.Current, requestId)
'@ -replace "`r`n", "`n"
    $fail2 = @'
            Else
                CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
                catalogMultiSelectPosted = Nothing
'@ -replace "`r`n", "`n"
    if (-not $multi.Contains($fail) -or -not $multi.Contains($fail2)) { $errors.Add('S03 ramo del lotto fallito diverso') }
    if ([regex]::Matches($vb, 'ForgetAbandonedIntent\(').Count -ne 1) { $errors.Add('S03 ForgetAbandonedIntent altrove') }
    if ($multi.Contains('hfCartMutationRequestId.Value =')) { $errors.Add('S03 id rinnovato') }
    # S04: scheda e servizio.
    $sync = Get-Block $card '    Private Sub SyncLegacyServerControls()'
    if (-not $card.Contains('    Public Property LegacyQuantityOverride As String') -or -not $card.Contains('    Public Property LegacyMultiSelectChecked As Boolean')) { $errors.Add('S04 proprieta della scheda') }
    if (-not $sync.Contains('tbQuantita.Text = NormalizeQuantityText(If(String.IsNullOrEmpty(LegacyQuantityOverride), QuantityText, LegacyQuantityOverride))')) { $errors.Add('S04 quantita ripristinata') }
    if (-not $sync.Contains('If LegacyMultiSelectChecked AndAlso Purchasable Then CheckBox_SelezioneMultipla.Checked = True')) { $errors.Add('S04 spunta ripristinata') }
    $forget = Get-Block $svc '    Public Shared Sub ForgetAbandonedIntent('
    if (-not $forget.Contains('If Not String.Equals(existing.State, "pending", StringComparison.OrdinalIgnoreCase) Then Return') -or
        $forget.IndexOf('registry.Remove(normalized)') -lt $forget.IndexOf('"pending"')) { $errors.Add('S04 Forget non limitato a pending') }
    return $errors
}

$vb = Read-Repo 'articoli.aspx.vb'
$card = Read-Repo 'Public/ui/controls/ProductCard.ascx.vb'
$svc = Read-Repo 'App_Code/CartMutationIdempotencyService.vb'
$e = @(Test-Source $vb $card $svc)
foreach ($x in $e) { Write-Output ('  ' + $x) }
Check ($e.Count -eq 0) 'S01-S04 sorgente'

$mutants = [ordered]@{
    'M01 senza ripristino' = { param($v, $c, $s) @((Mutate $v "        ApplyCatalogMultiSelectPostedState(card, dataItem)`n" '' 'M01'), $c, $s) }
    'M02 ripristino prima della quantita del carrello' = { param($v, $c, $s) @((Mutate $v "        If cartQty > 0D Then card.QuantityText = FormatCatalogCartQuantity(cartQty)`n        ApplyCatalogMultiSelectPostedState(card, dataItem)`n" "        ApplyCatalogMultiSelectPostedState(card, dataItem)`n        If cartQty > 0D Then card.QuantityText = FormatCatalogCartQuantity(cartQty)`n" 'M02'), $c, $s) }
    'M03 chiave dal modello' = { param($v, $c, $s) @((Mutate $v 'BuildCatalogMultiSelectKey(articleId, GetTCIdFromContainer(dataItem))' 'BuildCatalogMultiSelectKey(articleId, card.TCId)' 'M03'), $c, $s) }
    'M04 Forget anche con esito ignoto' = { param($v, $c, $s) @((Mutate $v "                CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)`n" "                CartMutationIdempotencyService.ForgetAbandonedIntent(HttpContext.Current, requestId)`n" 'M04'), $c, $s) }
    'M05 Forget di ogni stato' = { param($v, $c, $s) @($v, $c, (Mutate $s '        If Not String.Equals(existing.State, "pending", StringComparison.OrdinalIgnoreCase) Then Return' '' 'M05')) }
    'M06 ripristino dopo Completed' = { param($v, $c, $s) @((Mutate $v "Case CartMutationIntentDecision.Completed`n                catalogMultiSelectPosted = Nothing`n" "Case CartMutationIntentDecision.Completed`n" 'M06'), $c, $s) }
    'M07 spunta senza Purchasable' = { param($v, $c, $s) @($v, (Mutate $c 'If LegacyMultiSelectChecked AndAlso Purchasable Then' 'If LegacyMultiSelectChecked Then' 'M07'), $s) }
    'M08 TCId non canonico' = { param($v, $c, $s) @((Mutate $v 'If(tcId > 0, tcId, -1)' 'tcId' 'M08'), $c, $s) }
}
foreach ($name in $mutants.Keys) {
    $m = & $mutants[$name] $vb $card $svc
    Check (@(Test-Source $m[0] $m[1] $m[2]).Count -gt 0) ('mutante respinto: ' + $name)
}

# ---- Prove sul LAB ----
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $rowsJs = "(function(){return [].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled}).slice(0,3).map(function(c){return document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','hfID')).value}).join(',')})()"
    $cartJs = "[].slice.call(document.querySelectorAll('#ksMiniCartCanvas [data-ks-mini-quantity]')).map(function(e){return e.getAttribute('data-ks-id')+'x'+e.getAttribute('data-ks-quantity')}).sort().join(',')"
    function Find-Row([string]$id) { return "(function(){var c=[].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','hfID')).value==='" + $id + "'})[0];" }
    function Set-Row($b, [string]$id, [bool]$tick, [string]$qty) {
        $null = Invoke-KsJs $b ((Find-Row $id) + "if(c.checked!==" + $tick.ToString().ToLower() + ")c.click();var q=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));q.focus();q.select();return 1})()")
        if ($qty) { $null = Invoke-KsCdp $b 'Input.insertText' @{ text = $qty } }
    }
    function Row-State($b, [string]$id) { return [string](Invoke-KsJs $b ((Find-Row $id) + "if(!c)return 'missing';var q=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));return (c.checked?'on':'off')+'/'+q.value})()")) }
    # Invio come un clic: fuoco sul pulsante (blur del campo), modulo salvato con lo stesso contenuto che parte, requestSubmit.
    function Submit-Add($b, [string]$slot) {
        $null = Invoke-KsJs $b ("(function(){var btn=document.getElementById('MainContent_btnAggiungiSelezionati');btn.focus();var f=btn.form;var p=new URLSearchParams();new FormData(f,btn).forEach(function(v,k){if(typeof v==='string')p.append(k,v)});sessionStorage.setItem('" + $slot + "',p.toString());window.__ks_old=1;f.requestSubmit(btn);return 1})()")
        Start-Sleep -Milliseconds 1500; Wait-KsLoad $b; Start-Sleep -Milliseconds 800
    }
    function Replay($b, [string]$slot) {
        return [string](Invoke-KsJs $b ("fetch(location.href,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:sessionStorage.getItem('" + $slot + "'),redirect:'manual',credentials:'same-origin'}).then(function(r){return r.type+':'+r.status})"))
    }
    function Feedback($b) { return [string](Invoke-KsJs $b "((document.getElementById('MainContent_lblMultiSelectFeedback')||{}).textContent||'').trim()") }

    foreach ($page in $Pages) {
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
        try {
            $url = $BaseUrl + $page
            Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 1200
            $ids = @(([string](Invoke-KsJs $b $rowsJs)).Split(','))
            Check ($ids.Count -eq 3) ("LAB $page tre righe acquistabili " + ($ids -join ','))
            if ($ids.Count -lt 3) { continue }
            # 1. Rifiuto per giacenza: riga 0 con 9999, riga 1 con 3, riga 2 non spuntata con 7.
            Set-Row $b $ids[0] $true '9999'; Set-Row $b $ids[1] $true '3'; Set-Row $b $ids[2] $false '7'
            Submit-Add $b 'ks_refused'
            $fb = Feedback $b
            Check ($fb -like '*non sono stati aggiunti*') ("LAB $page rifiuto con messaggio '" + $fb + "'")
            $st = @((Row-State $b $ids[0]), (Row-State $b $ids[1]), (Row-State $b $ids[2])) -join ' '
            Check ($st -eq 'on/9999 on/3 off/7') ("LAB $page selezione conservata per articolo '" + $st + "'")
            Check (([string](Invoke-KsJs $b $cartJs)) -eq '') ("LAB $page carrello invariato dopo il rifiuto")
            # 2. Nuovo tentativo dalla stessa pagina (stesso id), solo la riga 1 (rispuntata qui: prova il blocco Collision anche da sola).
            Set-Row $b $ids[0] $false ''; Set-Row $b $ids[1] $true '3'
            Submit-Add $b 'ks_ok'
            $fb2 = Feedback $b
            $cart = [string](Invoke-KsJs $b $cartJs)
            Check ($cart -eq ($ids[1] + 'x3') -and -not ($fb2 -like '*Riprova*')) ("LAB $page nuovo tentativo aggiunto '" + $cart + "' '" + $fb2 + "'")
            # 3. Reinvio dei byte del POST rifiutato e di quello riuscito: nessuna modifica del carrello.
            $r1 = Replay $b 'ks_refused'; $r2 = Replay $b 'ks_ok'
            Open-KsUrl $b $url | Out-Null; Start-Sleep -Milliseconds 800
            $cart2 = [string](Invoke-KsJs $b $cartJs)
            Check ($cart2 -eq ($ids[1] + 'x3')) ("LAB $page reinvio dei due POST senza effetto '" + $cart2 + "' (" + $r1 + ' ' + $r2 + ')')
        } finally { Stop-KsBrowser $b }
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'ALL PASS'
