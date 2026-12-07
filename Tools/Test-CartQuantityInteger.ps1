[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB (ospite) con l'articolo 20063; carrello svuotato alla fine.
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/'
)

# CART-QTY-INTEGER-1A - il carrello accetta solo quantita intere da 1 a 9999 (07/12/2026).
# Prima l'aggiornamento di riga leggeva il campo con il parser dei prezzi ("0.5" -> 0,5, "0.002" -> 2, "1e3" -> 1000) e il
# server controllava solo > 0 (fino a 9999999): una riga 0,5 arrivava fino all'ordine. Ora una regola sola
# (App_Code/CartQuantityRule.vb): testo del campo solo cifre 1..9999, valore intero 1..9999 in aggiunta, aggiornamento e
# rivalidazione (caricamento, ordine); la fusione al login resta com'era. Parti: regola compilata con casi e mutazioni,
# cablaggio nel sorgente, -Lab: Edge reale. Solo ASCII.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Add-Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Count-Of([string]$text, [string]$needle) { return ([regex]::Matches($text, [regex]::Escape($needle))).Count }
$a = [string][char]0x00E0

# 1. Regola compilata da sola (una classe nuova per ogni variante del testo).
$script:compileIndex = 0
function Test-Rule([string]$source) {
    if ($source -eq '' -or -not $source.Contains('Public NotInheritable Class CartQuantityRule')) { return 'NO_SOURCE' }
    $script:compileIndex++
    $name = 'KsCartQuantityRuleProbe' + $script:compileIndex
    try { Add-Type -TypeDefinition ($source.Replace('Class CartQuantityRule', 'Class ' + $name)) -Language VisualBasic | Out-Null } catch { return 'NO_COMPILE' }
    $t = [type]$name
    $arabic = [string][char]0x0661 + [string][char]0x0662
    $okText = @(@('1', 1), @('9999', 9999), @(' 2 ', 2), @('0002', 2))
    $badText = @('0', '10000', '0.5', '0,5', '0.500', '0.002', '1e3', '+2', '-1', '1,125', '1.000', '', ' ', 'abc', $arabic, $null)
    foreach ($c in $okText) {
        $q = 0
        if (-not $t::TryParseLineText([string]$c[0], [ref]$q) -or $q -ne $c[1]) { return ('TEXT_OK ' + $c[0]) }
    }
    foreach ($c in $badText) {
        $q = 7
        if ($t::TryParseLineText($c, [ref]$q) -or $q -ne 0) { return ('TEXT_BAD ' + $c) }
    }
    foreach ($v in @([decimal]1, [decimal]2, [decimal]9999)) { if (-not $t::IsValidLineQuantity($v)) { return ('VALUE_OK ' + $v) } }
    foreach ($v in @([decimal]0, [decimal]0.5, [decimal]1.5, [decimal]-1, [decimal]10000, [decimal]9999.5, [decimal]1000000)) { if ($t::IsValidLineQuantity($v)) { return ('VALUE_BAD ' + $v) } }
    if ($t::MaxLineQuantity -ne 9999) { return 'MAX' }
    if ($t::InvalidLineQuantityMessage -cne ('Inserisci una quantit' + $a + ' intera da 1 a 9999.')) { return 'MESSAGE' }
    return 'OK'
}
$rule = Read-Repo 'App_Code/CartQuantityRule.vb'
$r = Test-Rule $rule
Add-Check ($r -eq 'OK') ('S01 regola: testo solo cifre 1..9999, valore intero 1..9999, messaggio (' + $r + ')')
if ($r -eq 'OK') {
    $mutants = @(
        @('M1 parser permissivo (qualunque testo, NumberStyles.Any)', '"^[0-9]{1,4}$"', '"^.{1,12}$"', 'NumberStyles.None', 'NumberStyles.Any'),
        @('M2 valore senza controllo intero', ' AndAlso Decimal.Truncate(quantity) = quantity', ''),
        @('M3 limite 9999999', 'Public Const MaxLineQuantity As Integer = 9999', 'Public Const MaxLineQuantity As Integer = 9999999')
    )
    foreach ($m in $mutants) {
        if (-not $rule.Contains($m[1]) -or ($m.Count -gt 3 -and -not $rule.Contains($m[3]))) { $failures.Add('MUTATION_ANCHOR_MISSING ' + $m[0]); continue }
        $mutated = $rule.Replace($m[1], $m[2])
        if ($m.Count -gt 3) { $mutated = $mutated.Replace($m[3], $m[4]) }
        Add-Check ((Test-Rule $mutated) -ne 'OK') ($m[0] + ' non rilevata')
    }
}

# 2. Cablaggio: ogni regola = file, testo nuovo (conteggio), testo vecchio che non deve restare.
$cart = Read-Repo 'carrello.aspx.vb'
$wiring = @(
    @('S02 riga del carrello letta con la regola del testo', 'carrello.aspx.vb', 'If tbQta IsNot Nothing AndAlso CartQuantityRule.TryParseLineText(tbQta.Text, parsedQuantity) Then r.Qnt = parsedQuantity', 1, 'r.Qnt = ParseDecimalForDb('),
    @('S03 aggiornamento bloccato dalla regola del valore', 'carrello.aspx.vb', 'If Not CartQuantityRule.IsValidLineQuantity(row.Qnt) Then', 1, 'If row.Qnt <= 0D Then'),
    @('S04 messaggio unico nell''aggiornamento', 'carrello.aspx.vb', '.ErrorMessage = CartQuantityRule.InvalidLineQuantityMessage', 1, ''),
    @('S05 controllo prima dell''ordine con la regola del testo', 'carrello.aspx.vb', 'If Not CartQuantityRule.TryParseLineText(Qta.Text, parsedQuantity) Then', 2, 'ParseDecimalForDb(Qta.Text, 0D) <= 0D'),
    @('S06 servizio: quantita finale con la regola', 'App_Code/CartMutationService.vb', 'Return CartQuantityRule.IsValidLineQuantity(quantity)', 1, 'quantity <= 9999999.99999999D'),
    @('S07 rivalidazione: parametro', 'App_Code/CartPriceRevalidationHelper.vb', ('Optional ByVal propagateTransactionTransientErrors As Boolean = False,' + "`n" + '                                          Optional ByVal enforceLineQuantityRule As Boolean = True)'), 1, ''),
    @('S08 rivalidazione: ogni riga', 'App_Code/CartPriceRevalidationHelper.vb', 'If enforceLineQuantityRule AndAlso Not CartQuantityRule.IsValidLineQuantity(row.Quantity) Then', 1, ''),
    @('S09 fusione al login invariata', 'App_Code/CartOwnershipService.vb', 'True, True, Nothing, True, False)', 1, ''),
    @('S10 testo di Qnt_Errata', 'carrello.aspx', ('Inserisci una quantit' + $a + ' intera da 1 a 9999 oppure rimuovi l''articolo dal carrello.'), 1, 'minore o uguale a 0')
)
foreach ($w in $wiring) {
    $text = Read-Repo $w[1]
    $ok = ((Count-Of $text $w[2]) -eq $w[3]) -and ($w[4] -eq '' -or -not $text.Contains($w[4]))
    Add-Check $ok $w[0]
}
$helper = Read-Repo 'App_Code/CartPriceRevalidationHelper.vb'
$i = $helper.IndexOf('If enforceLineQuantityRule AndAlso Not CartQuantityRule.IsValidLineQuantity(row.Quantity) Then')
$j = $helper.IndexOf('Dim resolved As CartResolvedPrice = ResolveStandardPrice(')
Add-Check ($i -gt 0 -and $j -gt $i -and $helper.Substring($i, $j - $i).Contains('result.ErrorMessage = CartQuantityRule.InvalidLineQuantityMessage')) 'S11 rivalidazione: controllo dopo gli override e prima del prezzo, messaggio unico'

# 3. LAB: Edge reale da ospite sull'articolo 20063, carrello svuotato alla fine.
if ($Lab) {
    $root = $repoRoot; $utf8 = New-Object Text.UTF8Encoding($false); $e2e = New-Object System.Collections.Generic.List[string]
    . (Join-Path $repoRoot 'Tools\KeepStoreLabSiteHttp.ps1')
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $labUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
    if ((Get-Scalar "SELECT @@server_uuid AS ksval;") -ne $labUuid) { throw 'LAB_IDENTITY' }
    $art = 20063
    function Wait-NewPage($b) {
        for ($k = 0; $k -lt 80; $k++) {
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
    function Get-RowQnt([int]$rowId) { return [string](Get-Scalar ("SELECT CAST(Qnt AS DECIMAL(20,8)) AS ksval FROM carrello WHERE ID = " + $rowId + ";")) }
    function Get-Message($b) { return [string](Invoke-KsJs $b "(function(){var p=document.querySelector('.ks-price-revalidation-alert');return p?p.innerText:'';})()") }
    # Valore scritto nel campo come lo invierebbe un client senza i controlli del browser, poi "Aggiorna" della riga.
    function Send-RowQuantity($b, [string]$value) {
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Milliseconds 1200
        $js = "(function(){var r=document.querySelector('tr.tf-cart-item[data-ks-article-id=""" + $art + """]');if(!r)return 'norow';var q=r.querySelector('.quantity-product');var u=r.querySelector('.ks-cart-qty-fallback');if(!q||!u)return 'nocontrol';q.removeAttribute('maxlength');q.removeAttribute('pattern');q.form.noValidate=true;q.value=" + (ConvertTo-Json $value -Compress) + ";window.__ksMark=1;u.click();return 'ok'})()"
        $res = [string](Invoke-KsJs $b $js)
        if ($res -ne 'ok') { throw ('CART_ROW_CONTROL ' + $res) }
        Wait-NewPage $b
    }
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        Clear-Cart $b
        Open-KsUrl $b ($BaseUrl + 'articolo.aspx?id=' + $art + '&TCid=-1') | Out-Null; Start-Sleep -Milliseconds 1500
        $res = [string](Invoke-KsJs $b "(function(){var b=document.getElementById('MainContent_btnAddToCart');if(!b)return 'nobutton';window.__ksMark=1;document.getElementById('MainContent_txtQty').value='1';b.click();return 'ok'})()")
        if ($res -ne 'ok') { throw ('PDP_NOT_PURCHASABLE ' + $res) }
        Wait-NewPage $b
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Milliseconds 1200
        $rowId = [int](Invoke-KsJs $b ("(function(){var r=document.querySelector('tr.tf-cart-item[data-ks-article-id=""" + $art + """]');return r?parseInt(r.getAttribute('data-ks-cart-row-id'),10):0})()"))
        if ($rowId -le 0) { throw 'CART_ROW_MISSING' }
        Add-Check ((Get-RowQnt $rowId) -eq '1.00000000') 'L01 riga aggiunta con 1 pezzo'
        $n = 2
        foreach ($v in @('0.5', '0,5', '1.5', '0.002', '1e3', '10000')) {
            Send-RowQuantity $b $v
            $q = Get-RowQnt $rowId
            $m = Get-Message $b
            Add-Check ($q -eq '1.00000000' -and $m.Contains('intera da 1 a 9999')) ('L' + $n.ToString('00') + ' quantita ' + $v + ' rifiutata: Qnt ' + $q + ' messaggio [' + $m + ']')
            $n++
        }
        Send-RowQuantity $b '2'
        Add-Check ((Get-RowQnt $rowId) -eq '2.00000000') 'L08 quantita 2 accettata'
        # Riga gia salvata a 0,5 (come le righe storiche): la pagina la segnala e "Aggiorna" non la lascia passare.
        $null = Invoke-Sql ("UPDATE carrello SET Qnt = 0.5 WHERE ID = " + $rowId + " AND ArticoliId = " + $art + " AND @@server_uuid = '" + $labUuid + "';") -Write
        Open-KsUrl $b ($BaseUrl + 'carrello.aspx') | Out-Null; Start-Sleep -Milliseconds 1200
        $m = Get-Message $b
        Add-Check ($m.Contains('intera da 1 a 9999')) ('L09 riga salvata a 0,5 segnalata al caricamento [' + $m + ']')
        Send-RowQuantity $b '0,5'
        $q = Get-RowQnt $rowId
        Add-Check ($q -eq '0.50000000' -and (Get-Message $b).Contains('intera da 1 a 9999')) ('L10 riga salvata a 0,5 ancora bloccata (Qnt ' + $q + ')')
        Send-RowQuantity $b '1'
        Add-Check ((Get-RowQnt $rowId) -eq '1.00000000') 'L11 il cliente corregge a 1'
    } finally {
        try { Clear-Cart $b } catch { }
        Stop-KsBrowser $b
        Close-LabSite
    }
    foreach ($x in $e2e) { $failures.Add($x) }
}

if ($passes -eq 0) { $failures.Add('ZERO_CHECKS nessun controllo eseguito') }
Write-Host ('Test-CartQuantityInteger: ' + $passes + ' ok, ' + $failures.Count + ' fallimenti')
foreach ($f in $failures) { Write-Host ('  FAIL ' + $f) }
if ($failures.Count -gt 0) { exit 1 }
exit 0
