[CmdletBinding()]
param(
    # Prove nel browser e con curl sul sito del LAB (1280 px, carrello anonimo nuovo a ogni prova).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Fotografia del riquadro Gruppi della stable (da prendere PRIMA di copiare i file del task sul LAB) e confronto.
    [string]$CaptureBaseline = '',
    [string]$BaselineFile = '',
    # Corpo massimo del 302 dopo l'aggiunta riuscita (stable: 535.941 B, cioe tutta la pagina).
    [int]$MaxRedirectBodyBytes = 2048
)

# SITE-PERF-2C3 - catalogo: dopo "Aggiungi selezionati" riuscito la risposta e solo il redirect (06/12/2026).
# Prima (LAB): il POST rediretto rifaceva CaricaArticoli, tutte le query (risultati, filtri, gruppi due volte) e scriveva
# l'intera pagina nel corpo del 302 (535.941 B, 0,85-0,94 s su ?q=cavo); il master consumava nel POST il messaggio del
# carrello, che quindi non compariva mai dopo il redirect. Ora EndCatalogPageAfterCartRedirect rende invisibile la pagina
# (nessun PreRender ne Render di pagina, master e controlli), LoadComplete e PreRenderComplete escono; il messaggio arriva
# al GET. Con un solo articolo il messaggio dice nome e tipo (aggiunto / quantita aggiornata / gia nel carrello); con piu
# articoli "N prodotti aggiunti" solo se tutti aumentano. FormView1 (tabella vuota, stessa query dei gruppi, innescata
# anche sul segnaposto da TitoloCategoria) e TitoloCategoria (titolo sempre sovrascritto da EnsureCatalogSeo) sono tolti.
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
function Get-Block([string]$vb, [string]$header) {
    $i = $vb.IndexOf($header)
    if ($i -lt 0) { return '' }
    $j = $vb.IndexOf("`n    End Sub", $i)
    if ($j -lt 0) { return '' }
    return $vb.Substring($i, $j - $i)
}

# ---- Controlli di sorgente ----
function Test-Source([string]$vb, [string]$aspx) {
    $errors = New-Object System.Collections.Generic.List[string]
    # S01: niente FormView1 ne TitoloCategoria; DataList1 resta sulla stessa sorgente dei gruppi.
    if ($aspx -match 'FormView1' -or $vb -match 'FormView1' -or $vb -match 'TitoloCategoria') { $errors.Add('S01 FormView1/TitoloCategoria presenti') }
    if ($aspx -notmatch '<asp:DataList ID="DataList1" runat="server" DataSourceID="sdsGruppo"') { $errors.Add('S01 DataList1 dei gruppi mancante') }

    # S02: fine pagina dopo il redirect del carrello.
    $end = Get-Block $vb '    Private Sub EndCatalogPageAfterCartRedirect()'
    $want = "    Private Sub EndCatalogPageAfterCartRedirect()`n        catalogCartRedirected = True`n        Me.Visible = False`n        Response.Redirect(Request.RawUrl, False)`n        Context.ApplicationInstance.CompleteRequest()"
    if ($end -ne $want) { $errors.Add('S02 EndCatalogPageAfterCartRedirect diverso') }
    $lc = Get-Block $vb '    Protected Sub Page_LoadComplete('
    $lines = @($lc -split "`n")
    if ($lines.Count -lt 2 -or $lines[1].Trim() -ne 'If catalogCartRedirected Then Return' -or $lc.IndexOf('If catalogCartRedirected Then Return') -gt $lc.IndexOf('CaricaArticoli()')) { $errors.Add('S02 LoadComplete non esce per primo') }
    $prc = Get-Block $vb '    Protected Sub Page_PreRenderComplete('
    if (@($prc -split "`n")[1].Trim() -ne 'If catalogCartRedirected Then Return') { $errors.Add('S02 PreRenderComplete non esce') }
    # Il flag si accende solo nel successo, dopo CompleteIntent (due chiamate: multipla viva, singola non collegata).
    $calls = [regex]::Matches($vb, 'EndCatalogPageAfterCartRedirect\(\)').Count
    if ($calls -ne 3) { $errors.Add('S02 chiamate di EndCatalogPageAfterCartRedirect: ' + $calls) }
    if ([regex]::Matches($vb, 'catalogCartRedirected = True').Count -ne 1) { $errors.Add('S02 flag acceso altrove') }
    if ([regex]::Matches($vb, 'Response\.Redirect\(Request\.RawUrl, False\)').Count -ne 1) { $errors.Add('S02 redirect del carrello fuori dal metodo') }
    $multi = Get-Block $vb '    Private Sub ProcessSelezioneMultipla()'
    $okTail = "        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)`n        StoreCatalogBatchFeedback(batchResult)`n        ClearCatalogCartMutationSession()`n        EndCatalogPageAfterCartRedirect()"
    if (-not $multi.EndsWith($okTail)) { $errors.Add('S02 coda del successo multiplo diversa') }
    if ($multi.Substring(0, [Math]::Max(0, $multi.Length - $okTail.Length)).Contains('EndCatalogPageAfterCartRedirect')) { $errors.Add('S02 fine pagina prima del successo') }
    $single = Get-Block $vb '    Private Sub AddToCartFromItem('
    if ($single -notmatch "CompleteIntent\(HttpContext\.Current, requestId\)\n\s+StoreCatalogCartFeedback\(1, result\.ProductName, result\.ArticleId, result\.TCId\)\n\s+ClearCatalogCartMutationSession\(\)\n\s+EndCatalogPageAfterCartRedirect\(\)") { $errors.Add('S02 ramo singolo diverso') }

    # S03: messaggio del lotto.
    $fb = Get-Block $vb '    Private Sub StoreCatalogBatchFeedback('
    $wantFb = @'
    Private Sub StoreCatalogBatchFeedback(ByVal batchResult As CartStandardBatchMutationResult)
        If batchResult Is Nothing OrElse batchResult.Items Is Nothing OrElse batchResult.Items.Count = 0 Then Return
        If batchResult.Items.Count = 1 Then
            Dim item As CartStandardMutationResult = batchResult.Items(0)
            If item Is Nothing Then Return
            StoreCatalogCartFeedback(1, item.ProductName, item.ArticleId, item.TCId)
            If item.Quantity < item.PreviousQuantity Then
                Session("ks_cart_feedback_kind") = "updated"
            ElseIf item.Quantity = item.PreviousQuantity Then
                Session("ks_cart_feedback_kind") = "unchanged"
            End If
            Return
        End If
        For Each item As CartStandardMutationResult In batchResult.Items
            If item Is Nothing OrElse item.Quantity <= item.PreviousQuantity Then Return
        Next
        StoreCatalogCartFeedback(batchResult.Items.Count, String.Empty, 0, -1)
'@ -replace "`r`n", "`n"
    if ($fb -ne $wantFb.TrimEnd("`n")) { $errors.Add('S03 StoreCatalogBatchFeedback diverso') }
    $store = Get-Block $vb '    Private Sub StoreCatalogCartFeedback('
    if ($store -notmatch 'Session\("ks_cart_feedback_kind"\) = If\(count = 1, "single", "multi"\)') { $errors.Add('S03 tipo base del messaggio cambiato') }
    return $errors
}

$vb = Read-Repo 'articoli.aspx.vb'
$aspx = Read-Repo 'articoli.aspx'
$e = @(Test-Source $vb $aspx)
Check ($e.Count -eq 0) ('S01-S03 sorgente ' + ($e -join '; '))

$mutants = [ordered]@{
    'M01 flag non acceso'                 = @{ vb = (Mutate $vb "        catalogCartRedirected = True`n        Me.Visible" "        Me.Visible" 'M01') }
    'M02 pagina non invisibile'           = @{ vb = (Mutate $vb "        Me.Visible = False`n" '' 'M02') }
    'M03 LoadComplete senza uscita'       = @{ vb = (Mutate $vb "Handles Me.LoadComplete`n        If catalogCartRedirected Then Return`n" "Handles Me.LoadComplete`n" 'M03') }
    'M04 uscita dopo CaricaArticoli'      = @{ vb = (Mutate (Mutate $vb "Handles Me.LoadComplete`n        If catalogCartRedirected Then Return`n" "Handles Me.LoadComplete`n" 'M04a') "        CaricaArticoli()`n        BindActiveFilters()" "        CaricaArticoli()`n        If catalogCartRedirected Then Return`n        BindActiveFilters()" 'M04b') }
    'M05 fine pagina prima di CompleteIntent' = @{ vb = (Mutate $vb "        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)`n        StoreCatalogBatchFeedback(batchResult)" "        EndCatalogPageAfterCartRedirect()`n        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)`n        StoreCatalogBatchFeedback(batchResult)" 'M05') }
    'M06 multi anche con riduzione'       = @{ vb = (Mutate $vb 'item.Quantity <= item.PreviousQuantity Then Return' 'item.Quantity < 0D Then Return' 'M06') }
    'M07 tipo fisso single'               = @{ vb = (Mutate $vb "                Session(""ks_cart_feedback_kind"") = ""updated""" "                Session(""ks_cart_feedback_kind"") = ""single""" 'M07') }
    'M08 FormView1 rimesso'               = @{ aspx = (Mutate $aspx '<asp:DataList ID="DataList1"' '<asp:FormView ID="FormView1" runat="server" DataSourceID="sdsGruppo"></asp:FormView><asp:DataList ID="DataList1"' 'M08') }
}
foreach ($k in $mutants.Keys) {
    $m = $mutants[$k]
    $mv = if ($m.ContainsKey('vb')) { $m.vb } else { $vb }
    $ma = if ($m.ContainsKey('aspx')) { $m.aspx } else { $aspx }
    $me = @(Test-Source $mv $ma)
    Check ($me.Count -gt 0) ("$k rilevato dai controlli di sorgente")
}

if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $uriBase = [Uri]$BaseUrl
    $resolve = $uriBase.Host + ':' + $uriBase.Port + ':127.0.0.1'
    function Curl-Get([string]$u, [string]$out) {
        return (& curl.exe -s -k --noproxy '*' --resolve $resolve -o $out -w '%{http_code}|%{time_starttransfer}' ($BaseUrl + $u))
    }
    # Riquadro Gruppi (senza FormView1): fotografia e confronto con la stable.
    $groupPages = @('articoli.aspx?st=1&ct=2', 'articoli.aspx?st=11', 'articoli.aspx?q=cavo', 'articoli.aspx?q=cavo&mr=297', 'articoli.aspx?q=zzzqqq')
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('ks2c3-' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory $tmpDir
    try {
        $shot = [ordered]@{}
        foreach ($p in $groupPages) {
            $f = Join-Path $tmpDir 'g.html'
            $w = Curl-Get $p $f
            $html = [IO.File]::ReadAllText($f)
            $m = [regex]::Match($html, '(?s)<details id="MainContent_facetGruppi".*?</details>')
            $panel = if ($m.Success) { [regex]::Replace($m.Value, '(?s)\s*<table cellspacing="0" id="MainContent_FormView1">.*?</table>', '') } else { '(assente)' }
            $shot[$p] = $panel
            $title = [regex]::Match($html, '(?s)<title>\s*(.*?)\s*</title>').Groups[1].Value
            if (-not $CaptureBaseline) {
                Check ($w -like '200|*') ("LAB GET $p 200 ($w)")
                Check (-not $html.Contains('MainContent_FormView1')) ("LAB $p senza la tabella vuota FormView1")
                Check ($title -like 'Catalogo prodotti *') ("LAB $p titolo '$title'")
            }
        }
        if ($CaptureBaseline) {
            $shot | ConvertTo-Json -Depth 3 | Set-Content -Encoding UTF8 $CaptureBaseline
            Write-Output ('BASELINE_WRITTEN ' + $shot.Count)
            exit 0
        }
        if ($BaselineFile) {
            $base = Get-Content -Raw -Encoding UTF8 $BaselineFile | ConvertFrom-Json
            foreach ($p in $groupPages) { Check ($shot[$p] -eq [string]$base.$p) ("LAB $p riquadro Gruppi uguale alla stable (senza FormView1)") }
        }

        $pickJs = "(function(n,q){var boxes=[].slice.call(document.querySelectorAll('input[type=checkbox][id*=""CheckBox_SelezioneMultipla""]')),k=0;for(var i=0;i<boxes.length&&k<n;i++){var c=boxes[i];if(c.disabled)continue;var card=c.closest('[data-ks-purchasable]');if(card&&card.getAttribute('data-ks-purchasable')==='0')continue;c.checked=true;var t=document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita'));if(t&&q>0)t.value=String(q);k++;}return k;})(__N__,__Q__)"
        $bodyJs = "(function(){var b=document.getElementById('MainContent_btnAggiungiSelezionati');var fd=new FormData(b.form);fd.append(b.name,b.value);return new URLSearchParams(fd).toString();})()"
        $stateJs = "(function(){var t=document.querySelector('[id`$=pnlCartFeedbackToast]');return JSON.stringify({toast:t?t.textContent.replace(/\s+/g,' ').trim():'',count:((document.querySelector('[data-ks-cart-count]')||{}).textContent||'').trim(),fb:((document.getElementById('MainContent_lblMultiSelectFeedback')||{}).textContent||'').trim(),err:(window.__e||[]).length})})()"
        function Read-State($b) { return (([string](Invoke-KsJs $b $stateJs)) | ConvertFrom-Json) }
        # POST del modulo con i cookie del browser, senza seguire il redirect.
        function Post-Form($b, [string]$page, [int]$n, [int]$q, [string]$label) {
            $picked = [int](Invoke-KsJs $b ($pickJs.Replace('__N__', [string]$n).Replace('__Q__', [string]$q)))
            [IO.File]::WriteAllText((Join-Path $tmpDir 'body.txt'), [string](Invoke-KsJs $b $bodyJs))
            $cookies = (Invoke-KsCdp $b 'Network.getCookies' @{ urls = @($BaseUrl + $page) })['cookies']
            $lines = @('# Netscape HTTP Cookie File')
            foreach ($c in $cookies) { $lines += (@($uriBase.Host, 'FALSE', $c['path'], $(if ($c['secure']) { 'TRUE' } else { 'FALSE' }), '0', $c['name'], $c['value']) -join "`t") }
            [IO.File]::WriteAllLines((Join-Path $tmpDir 'c.txt'), $lines)
            $out = Join-Path $tmpDir 'post.html'
            $w = & curl.exe -s -k --noproxy '*' --resolve $resolve -b (Join-Path $tmpDir 'c.txt') -H 'Content-Type: application/x-www-form-urlencoded' --data-binary ('@' + (Join-Path $tmpDir 'body.txt')) -o $out -w '%{http_code}|%{size_download}|%{time_total}|%{redirect_url}' ($BaseUrl + $page)
            $parts = $w -split '\|'
            return [pscustomobject]@{ Picked = $picked; Status = $parts[0]; Bytes = [int]$parts[1]; Seconds = [double]::Parse($parts[2], [Globalization.CultureInfo]::InvariantCulture); Location = $parts[3]; Html = [IO.File]::ReadAllText($out) }
        }
        $pages = @('articoli.aspx?st=11&disponibile=1', 'articoli.aspx?q=cavo&disponibile=1')
        foreach ($p in $pages) {
            # TTFB del GET della stessa pagina (mediana di 3, a caldo).
            $ttfb = @(1..3 | ForEach-Object { [double]::Parse(((Curl-Get $p (Join-Path $tmpDir 'x.html')) -split '\|')[1], [Globalization.CultureInfo]::InvariantCulture) } | Sort-Object)[1]
            foreach ($n in @(2, 1)) {
                $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
                try {
                    $null = Invoke-KsCdp $b 'Page.addScriptToEvaluateOnNewDocument' @{ source = "window.__e=[];window.addEventListener('error',function(e){window.__e.push(e.message)});" }
                    Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 1500
                    $r = Post-Form $b $p $n 0 "$p x$n"
                    Check ($r.Picked -eq $n) ("LAB $p x$n spuntati $n (" + $r.Picked + ')')
                    Check ($r.Status -eq '302' -and $r.Location -eq ($BaseUrl + $p)) ("LAB $p x$n 302 alla stessa pagina (" + $r.Status + ' ' + $r.Location + ')')
                    Check ($r.Bytes -le $MaxRedirectBodyBytes -and -not $r.Html.Contains('lvProdotti')) ("LAB $p x$n corpo del 302 senza pagina: " + $r.Bytes + ' B')
                    Check ($r.Seconds -le ($ttfb * 0.5)) ("LAB $p x$n POST " + [Math]::Round($r.Seconds * 1000) + ' ms <= 50% del TTFB del GET ' + [Math]::Round($ttfb * 1000) + ' ms')
                    Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 800
                    $s = Read-State $b
                    Check ($s.count -eq [string]$n) ("LAB $p x$n contatore $n (" + $s.count + ')')
                    if ($n -eq 2) { $ok = ($s.toast -like '*Prodotti aggiunti al carrello*2 prodotti sono stati aggiunti*') } else { $ok = ($s.toast -like '*Prodotto aggiunto al carrello*stato aggiunto al tuo carrello*Nel carrello attivo: 1 pz.*') }
                    Check $ok ("LAB $p x$n messaggio nel GET dopo il redirect: '" + $s.toast + "'")
                    Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 800
                    $s2 = Read-State $b
                    Check ($s2.toast -eq '' -and $s2.err -eq 0) ("LAB $p x$n messaggio una volta sola, nessun errore JavaScript")
                    # Replay dello stesso POST: nessuna seconda aggiunta.
                    $rep = Post-Form $b $p $n 0 "$p x$n replay"
                    Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 500
                    $s3 = Read-State $b
                    Check ($s3.count -eq [string]$n) ("LAB $p x$n dopo un nuovo invio il contatore resta $n (" + $rep.Status + ' ' + $s3.count + ')')
                } finally { Stop-KsBrowser $b }
            }
        }
        # Riduzione: un articolo portato a 2 e poi a 1 -> "Quantita aggiornata".
        $p = 'articoli.aspx?st=11&disponibile=1'
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
        try {
            Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 1500
            $r = Post-Form $b $p 1 2 'riduzione passo 1'
            Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 800
            $s = Read-State $b
            Check ($r.Status -eq '302' -and $s.count -eq '2') ("LAB riduzione passo 1: quantita 2 (" + $r.Status + ' ' + $s.count + ')')
            $r = Post-Form $b $p 1 1 'riduzione passo 2'
            Open-KsUrl $b ($BaseUrl + $p) | Out-Null; Start-Sleep -Milliseconds 800
            $s = Read-State $b
            Check ($r.Status -eq '302' -and $s.count -eq '1' -and $s.toast -like '*Quantit*aggiornata*Nel carrello attivo: 1 pz.*') ("LAB riduzione passo 2: '" + $s.toast + "' contatore " + $s.count)
        } finally { Stop-KsBrowser $b }
    } finally { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'SITE_PERF_2C3_PASS'
