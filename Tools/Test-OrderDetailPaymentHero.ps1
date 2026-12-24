# ORDER-DETAIL-PAYMENT-HERO-1A: the header of the order detail (icon, badge, title, text, second illustration, notice after the
# payment return) follows the payment state stored in the database (Pagato, StatoPagamentoWeb, StatiId), never the querystring.
# Texts approved by the PO on 12/12/2026. Oracle 1: the real App_Code/KeepStoreOrderHeroState.vb compiled (Strict) and run on the
# whole matrix. Oracle 2: page markup and code-behind use the resolver; the stored payment message is encoded and the paid flag
# wins over it; CSS has a rule for each state. Mutations on in-memory copies must turn the checks red. ASCII only (PS 5.1).
param([switch]$SkipMutations)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop') { throw 'WINDOWS_POWERSHELL_5_1_REQUIRED_FOR_CODEDOM' }
$root = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8).Replace("`r`n", "`n") }

function Test-All([string]$module, [string]$aspx, [string]$vb, [string]$css) {
    $fail = New-Object Collections.Generic.List[string]
    function Check([bool]$ok, [string]$name) { if (-not $ok) { $fail.Add($name) } }
    # --- Oracle 1: compiled resolver -------------------------------------------------------------------------------------------
    if ($module.Length -eq 0) { $fail.Add('U00 resolver module missing'); return $fail }
    $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
    $opts = New-Object CodeDom.Compiler.CompilerParameters
    $opts.GenerateInMemory = $true; [void]$opts.ReferencedAssemblies.Add('System.dll'); [void]$opts.ReferencedAssemblies.Add('Microsoft.VisualBasic.dll')
    $res = $provider.CompileAssemblyFromSource($opts, $module)
    if ($res.Errors.HasErrors) { $fail.Add('U00 resolver does not compile: ' + (($res.Errors | Select-Object -First 2 | ForEach-Object { $_.ErrorText }) -join '; ')); return $fail }
    $t = $res.CompiledAssembly.GetType('KeepStoreOrderHeroState')
    $resolve = $t.GetMethod('Resolve')
    function Resolve-Hero($p, $s, $o, [bool]$post) { return $resolve.Invoke($null, @($p, $s, $o, $post)) }
    function Get-HeroField($h, [string]$f) { return [string]$t.GetField($f).GetValue($h) }
    $exp = @{
        'cancelled' = @('is-cancelled', 'Ordine annullato', 'Ordine annullato')
        'failed' = @('is-failed', 'Pagamento non riuscito', 'Pagamento non riuscito')
        'payment-cancelled' = @('is-failed', 'Pagamento annullato', 'Pagamento annullato')
        'unknown' = @('is-neutral', 'Riepilogo ordine', 'Dettaglio ordine')
    }
    foreach ($post in @($true, $false)) {
        $thanks = if ($post) { 'Grazie per il tuo ordine' } else { 'Dettaglio ordine' }
        $okBadge = if ($post) { 'Ordine confermato' } else { 'Riepilogo ordine' }
        foreach ($p in @(0, 1, 2)) {
            foreach ($s in @(0, 1, 2, 3, 4, 5, 9, -7, $null, [DBNull]::Value, 'bad')) {
                foreach ($o in @(1, 2, 3)) {
                    $h = Resolve-Hero $p $s $o $post
                    $si = -1; if ($s -is [int]) { $si = $s }
                    if ($o -eq 3) { $k = 'cancelled' }
                    elseif ($p -eq 1 -or $si -eq 2) { $k = 'paid' }
                    elseif ($si -eq 3) { $k = 'failed' }
                    elseif ($si -eq 4) { $k = 'payment-cancelled' }
                    elseif ($si -eq 1 -or $p -eq 2) { $k = 'to-confirm' }
                    elseif ($si -eq 5) { $k = 'to-complete' }
                    elseif ($si -eq 0) { $k = 'offline' }
                    else { $k = 'unknown' }
                    $case = ('p=' + $p + ' s=' + $s + ' o=' + $o + ' post=' + $post)
                    Check ((Get-HeroField $h 'Kind') -eq $k) ('U01 kind ' + $k + ' ' + $case)
                    if ($exp.ContainsKey($k)) { Check ((Get-HeroField $h 'CssClass') -eq $exp[$k][0] -and (Get-HeroField $h 'BadgeHtml') -eq $exp[$k][1] -and (Get-HeroField $h 'TitleHtml') -eq $exp[$k][2]) ('U02 texts ' + $case) }
                    if ($k -eq 'paid' -or $k -eq 'offline') { Check ((Get-HeroField $h 'CssClass') -eq 'is-paid' -and (Get-HeroField $h 'BadgeHtml') -eq $okBadge -and (Get-HeroField $h 'TitleHtml') -eq $thanks -and (Get-HeroField $h 'IconHtml') -eq '&#10003;') ('U03 confirmed only when paid or offline ' + $case) }
                    if ($k -eq 'to-confirm') { Check ((Get-HeroField $h 'BadgeHtml') -eq 'Pagamento da confermare' -and (Get-HeroField $h 'TitleHtml') -eq $thanks -and (Get-HeroField $h 'CssClass') -eq 'is-pending') ('U04 to confirm ' + $case) }
                    if ($k -eq 'to-complete') { Check ((Get-HeroField $h 'BadgeHtml') -eq 'Pagamento da completare' -and (Get-HeroField $h 'TitleHtml') -eq $thanks -and (Get-HeroField $h 'CssClass') -eq 'is-pending') ('U05 to complete ' + $case) }
                    if ($k -ne 'paid' -and $k -ne 'offline') { Check ((Get-HeroField $h 'IconHtml') -ne '&#10003;' -and (Get-HeroField $h 'BadgeHtml') -ne 'Ordine confermato') ('U06 no confirmation without payment ' + $case) }
                    # notice: payreturn only decides whether to show it
                    $w = $false
                    $nOk = $h.PayReturnNotice('ok', [ref]$w); $wOk = $w
                    $nKo = $h.PayReturnNotice('ko', [ref]$w); $wKo = $w
                    $nNone = $h.PayReturnNotice('', [ref]$w)
                    Check ($null -eq $nNone -and $null -eq $h.PayReturnNotice('x', [ref]$w)) ('U07 no notice without ok/ko ' + $case)
                    if ($k -eq 'cancelled') { Check ($null -eq $nOk -and $null -eq $nKo) ('U08 no notice on cancelled ' + $case) }
                    elseif ($k -eq 'paid') { Check ($nOk -eq $nKo -and $nOk -like 'Pagamento ricevuto:*' -and -not $wOk -and -not $wKo) ('U09 paid notice ignores ko ' + $case) }
                    elseif ($k -eq 'failed' -or $k -eq 'payment-cancelled') { Check ($nOk -eq $nKo -and $nOk -like 'Pagamento non completato*' -and $wOk -and $wKo) ('U10 failed notice ignores ok ' + $case) }
                    else { Check ($nOk -like 'Pagamento ricevuto dal gateway*' -and -not $wOk -and $nKo -like 'Il pagamento non risulta ancora confermato*' -and $wKo) ('U11 pending notice ' + $case) }
                }
            }
        }
    }
    Check (([regex]::Replace($module, "(?m)^\s*'.*$", '')) -cnotmatch 'Request|HttpContext|QueryString|System\.Web') 'U12 resolver does not read the request'
    # --- Oracle 2: page ---------------------------------------------------------------------------------------------------------
    $hero = $aspx.IndexOf('<div class="ks-confirm-hero')
    $heroBlock = if ($hero -ge 0) { $aspx.Substring($hero, [Math]::Min(4000, $aspx.Length - $hero)) } else { '' }
    $heroBlock = $heroBlock.Substring(0, [Math]::Max(0, $heroBlock.IndexOf('<span class="ks-confirm-route">')))
    Check ($heroBlock.Contains('GetOrderHero(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("StatiId")).CssClass')) 'S01 hero class from the resolver'
    Check ($heroBlock.Contains('<span class="ks-confirm-kicker-icon" aria-hidden="true"><%# GetOrderHero(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("StatiId")).IconHtml %></span>')) 'S02 kicker icon from the resolver, hidden from screen readers'
    Check ($heroBlock.Contains('.BadgeHtml %>') -and $heroBlock.Contains('<h1><%# GetOrderHero(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("StatiId")).TitleHtml %></h1>') -and $heroBlock.Contains('.TextHtml %>')) 'S03 badge, title and text from the resolver'
    Check ($heroBlock.Contains('<span class="ks-confirm-package-check"><%# GetOrderHero(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("StatiId")).IconHtml %></span>') -and ([regex]::Matches($heroBlock, [string][char]0x2713)).Count -eq 0) 'S04 no fixed check mark in the header (kicker and illustration)'
    Check ($aspx.Contains('<%# HttpUtility.HtmlEncode(GetPaymentStatusDescription(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("DettaglioUltimoEsitoPagamentoWeb"))) %>')) 'S05 stored payment message encoded'
    $desc = $vb.Substring([Math]::Max(0, $vb.IndexOf('Protected Function GetPaymentStatusDescription(')))
    $iPaid = $desc.IndexOf('If pagato = 1 OrElse stato = 2 Then Return "Pagamento confermato."'); $iEsito = $desc.IndexOf('If esito <> "" Then Return esito')
    Check ($iPaid -ge 0 -and $iEsito -gt $iPaid) 'S06 paid wins over the stored message'
    $get = $vb.Substring([Math]::Max(0, $vb.IndexOf('Protected Function GetOrderHero(')))
    Check ($get.Contains('KeepStoreOrderHeroState.Resolve(pagatoObj, statoObj, statiIdObj, IsPostOrderContext())') -and $vb.Contains('_orderHero = ')) 'S07 page resolves once from the bound row'
    $cfg = $vb.Substring([Math]::Max(0, $vb.IndexOf('Private Sub ConfigurePayReturnMessage(')))
    $cfg = $cfg.Substring(0, [Math]::Max(0, $cfg.IndexOf('End Sub')))
    Check ($cfg.Contains('_orderHero.PayReturnNotice(Convert.ToString(Request.QueryString("payreturn")), warning)') -and $cfg -notmatch 'Pagamento ricevuto dal gateway|Pagamento non completato') 'S08 notice text from the resolved state'
    Check ($vb -notmatch 'Function GetOrderHeroBadge|Function GetOrderHeroTitle|Function GetOrderHeroText') 'S09 old context-only functions removed'
    $lab = $vb.Substring([Math]::Max(0, $vb.IndexOf('Protected Function GetPaymentStatusLabel(')))
    $lab = $lab.Substring(0, [Math]::Max(0, $lab.IndexOf('End Function')))
    Check ($lab.Contains('Return "Da confermare"') -and $lab.Contains('Return "Da completare"') -and $lab -notmatch 'In verifica') 'S10 overview labels 1 and 5 aligned with the header'
    foreach ($c in @('is-paid', 'is-failed', 'is-pending', 'is-cancelled', 'is-neutral')) {
        Check ($css.Contains('.ks-confirm-hero.' + $c + ' .ks-confirm-kicker-icon') -and $css.Contains('.ks-confirm-hero.' + $c + ' .ks-confirm-package-check')) ('S11 css state ' + $c)
    }
    Check ($aspx -match 'order-ui\.css"\) %>\?v=20261225-order-lines-mobile-1b') 'S12 cache buster of the detail page'
    return $fail
}

$module = Read-Repo 'App_Code/KeepStoreOrderHeroState.vb'
$aspx = Read-Repo 'documentidettaglio.aspx'
$vb = Read-Repo 'documentidettaglio.aspx.vb'
$css = Read-Repo 'Public/assets/keepstore/css/order-ui.css'
$f = Test-All $module $aspx $vb $css
if ($f.Count -gt 0) { $f | Select-Object -First 20 | ForEach-Object { Write-Host ('FAIL ' + $_) }; Write-Host ('RESULT=FAIL ' + $f.Count); exit 1 }
Write-Host 'PASS real sources'

if (-not $SkipMutations) {
    function Invoke-Mutation([string]$name, [string]$target, [string]$old, [string]$new) {
        $m = $module; $a = $aspx; $v = $vb; $c = $css
        switch ($target) { 'module' { $src = $m } 'aspx' { $src = $a } 'vb' { $src = $v } 'css' { $src = $c } }
        if (-not $src.Contains($old)) { throw ('MUTATION_NOT_APPLIED ' + $name) }
        $src = $src.Replace($old, $new)
        switch ($target) { 'module' { $m = $src } 'aspx' { $a = $src } 'vb' { $v = $src } 'css' { $c = $src } }
        $r = Test-All $m $a $v $c
        if ($r.Count -eq 0) { throw ('MUTATION_NOT_DETECTED ' + $name) }
        Write-Host ('PASS MUTATION_DETECTED ' + $name)
    }
    Invoke-Mutation 'M1 cancelled does not win' 'module' 'If orderStatus = OrderCancelledStatusId Then' 'If orderStatus = OrderCancelledStatusId AndAlso paidFlag <> 1 Then'
    Invoke-Mutation 'M2 any non-zero paid flag counts as paid' 'module' 'If paidFlag = 1 OrElse state = 2 Then' 'If paidFlag <> 0 OrElse state = 2 Then'
    Invoke-Mutation 'M3 unknown state shown as confirmed' 'module' 'If state = 0 Then' 'If state = 0 OrElse state < 0 OrElse state > 5 Then'
    Invoke-Mutation 'M4 notice from the querystring' 'module' '            Case KindPaid' '            Case KindPaid, KindFailed'
    Invoke-Mutation 'M5 fixed check in the illustration' 'aspx' '<span class="ks-confirm-package-check"><%# GetOrderHero(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("StatiId")).IconHtml %></span>' ('<span class="ks-confirm-package-check">' + [string][char]0x2713 + '</span>')
    Invoke-Mutation 'M6 stored message before paid' 'vb' '        If pagato = 1 OrElse stato = 2 Then Return "Pagamento confermato."' ('        If esito <> "" Then Return esito' + "`n" + '        If pagato = 1 OrElse stato = 2 Then Return "Pagamento confermato."')
    Invoke-Mutation 'M7 stored message not encoded' 'aspx' '<%# HttpUtility.HtmlEncode(GetPaymentStatusDescription(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("DettaglioUltimoEsitoPagamentoWeb"))) %>' '<%# GetPaymentStatusDescription(Eval("DettaglioPagato"), Eval("DettaglioStatoPagamentoWeb"), Eval("DettaglioUltimoEsitoPagamentoWeb")) %>'
}
Write-Host 'RESULT=PASS'
exit 0
