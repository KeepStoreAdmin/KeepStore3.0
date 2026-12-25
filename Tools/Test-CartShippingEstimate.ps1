[CmdletBinding()]
param([switch]$Mutants, [switch]$RulesOnly, [string]$ShotDir = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CART-SHIPPING-ESTIMATE-1A. Spedizione stimata nel riepilogo del carrello e vettore Predefinito nel passo di consegna.
# Parte R: compila il vero App_Code/CartShippingRules.vb (con segnaposto per le classi del sito che non servono) e prova le regole.
# Parte L (salvo -RulesOnly): sito LAB, utente di prova; la stima del carrello deve essere l'importo del vettore gia scelto
# aprendo il passo di consegna, e deve cambiare senza ricarica quando cambia la quantita. Le righe di prova del database LAB
# (vettore Predefinito, promozione) sono rimesse identiche. Nessun ordine. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$fail = 0; $checks = 0
function Assert-Est([string]$id, [bool]$ok, [string]$text) { $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }

$rulesFile = Join-Path $root 'App_Code\CartShippingRules.vb'
if (-not (Test-Path -LiteralPath $rulesFile)) { Assert-Est 'R00' $false 'App_Code/CartShippingRules.vb assente'; Write-Host 'CART_SHIPPING_ESTIMATE_FAIL'; exit 1 }
$rulesText = [IO.File]::ReadAllText($rulesFile)

$stubs = @'
Option Strict On
Imports System
Imports System.Data
Imports System.Web
Public Class CartAuthoritativeReadModel
    Public Items As DataTable, Free As DataTable, Std As DataTable
    Public HasOwner As Boolean = True, LoadSucceeded As Boolean = True, TotalNet As Decimal, TotalGross As Decimal
    Public Shared Function GetCurrent(c As HttpContext) As CartAuthoritativeReadModel
        Return Nothing
    End Function
    Public Function GetAllItems() As DataTable
        Return Items
    End Function
    Public Function GetFreeShippingItems() As DataTable
        Return Free
    End Function
    Public Function GetStandardItems() As DataTable
        Return Std
    End Function
End Class
Public Enum StorefrontVatDisplayMode
    VatExcluded = 1
    VatIncluded = 2
End Enum
Public Class StorefrontPriceDisplayContext
    Public CompanyId As Integer, PriceListId As Integer, DisplayMode As StorefrontVatDisplayMode, VatOverride As Nullable(Of Decimal)
End Class
Public Class StorefrontPriceDisplayContextProvider
    Public Shared Function GetCurrent(c As HttpContext) As StorefrontPriceDisplayContext
        Return Nothing
    End Function
End Class
Public Class StorefrontSeoTenantContext
    Public Shared Function Resolve(c As HttpContext) As Object
        Return Nothing
    End Function
End Class
Public Class CompareCommercialSnapshotHandler
    Public Shared Function InitializePriceContext(c As HttpContext, t As Object) As StorefrontPriceDisplayContext
        Return Nothing
    End Function
End Class
Public Class CartStorefrontOwnerScope
    Public CompanyId As Integer, Listino As Integer
End Class
Public Class CartStorefrontOwnerContext
    Public Shared Function Resolve(c As HttpContext) As CartStorefrontOwnerScope
        Return Nothing
    End Function
End Class
Public Class OrderStorefrontIdentity
    Public IsComplete As Boolean
End Class
Public Class OrderStorefrontContext
    Public Shared Function Resolve(c As HttpContext) As OrderStorefrontIdentity
        Return Nothing
    End Function
End Class
Public Class CheckoutDraftState
    Public DeliveryMethodId As Integer
End Class
Public Class CheckoutDraftService
    Public Shared Function TryReadSelectionForRetry(c As HttpContext, i As OrderStorefrontIdentity, ByRef d As CheckoutDraftState) As Boolean
        Return False
    End Function
End Class
Public Class KeepStoreLog
    Public Shared Sub [Error](a As String, b As String, e As Exception, c As HttpContext)
    End Sub
End Class
Public Module UiPriceFormatter
    Public Function FormatStorefrontValue(v As Object) As String
        Return ChrW(8364) & " " & String.Format(System.Globalization.CultureInfo.GetCultureInfo("it-IT"), "{0:N2}", v)
    End Function
End Module
'@

$work = Join-Path $env:TEMP ('ks-ship-est-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$null = [Reflection.Assembly]::LoadWithPartialName('System.Web')
[IO.File]::WriteAllText((Join-Path $work 'stubs.vb'), $stubs, $utf8)

# Ogni versione (vera o mutata) e un assembly proprio: si usa per riflessione, mai per nome di tipo.
$script:asmCount = 0
function Build-Rules([string]$text) {
    $script:asmCount++
    $src = Join-Path $work ('rules' + $script:asmCount + '.vb'); $dll = Join-Path $work ('rules' + $script:asmCount + '.dll')
    [IO.File]::WriteAllText($src, $text, $utf8)
    $o = & $vbc /nologo /target:library ('/out:' + $dll) /reference:System.dll /reference:System.Data.dll /reference:System.Xml.dll /reference:System.Web.dll /reference:System.Configuration.dll ('/reference:' + (Join-Path $root 'Bin\MySql.Data.dll')) (Join-Path $work 'stubs.vb') $src 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('compilazione delle regole: ' + (($o | Select-Object -First 6) -join ' ')) }
    return [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($dll))
}
function Call-Rule($asm, [string]$name, [object[]]$arguments) {
    # PowerShell avvolge gli oggetti: la riflessione vuole quelli veri; i valori per riferimento tornano nell'elenco del chiamante.
    $raw = New-Object 'object[]' $arguments.Count
    for ($i = 0; $i -lt $arguments.Count; $i++) { $raw[$i] = $arguments[$i]; if ($arguments[$i] -is [psobject]) { $raw[$i] = $arguments[$i].psobject.BaseObject } }
    $r = $asm.GetType('CartShippingRules').GetMethod($name).Invoke($null, $raw)
    for ($i = 0; $i -lt $arguments.Count; $i++) { $arguments[$i] = $raw[$i] }
    return $r
}
function New-Table([string[]]$cols, [object[]]$rows) {
    $t = New-Object Data.DataTable
    foreach ($c in $cols) { $ty = if ($c -eq 'Descrizione') { [string] } else { [decimal] }; $null = $t.Columns.Add($c, $ty) }
    foreach ($r in $rows) { $n = $t.NewRow(); for ($i = 0; $i -lt $cols.Count; $i++) { $n[$i] = if ($null -eq $r[$i]) { [DBNull]::Value } else { $r[$i] } }; $t.Rows.Add($n) }
    return , $t
}
function New-Std([object[]]$rows) { return , (New-Table @('id', 'Descrizione', 'Predefinito', 'CostoFisso') $rows) }
function New-Promo([object[]]$rows) { return , (New-Table @('id', 'Descrizione', 'CostoFisso', 'Costo_Percentuale', 'CostoMinimo', 'Soglia_Minima', 'PesoMax') $rows) }
function New-Totals($asm, [decimal]$net, [decimal]$gross, [decimal]$weight) {
    $t = [Activator]::CreateInstance($asm.GetType('CartShippingTotals'))
    $t.HasItems = $true; $t.TotalNet = $net; $t.TotalGross = $gross; $t.QualifyingNet = $net; $t.QualifyingGross = $gross; $t.TotalWeight = $weight
    return $t
}
function Get-ChoiceId($c) { if ($null -eq $c) { return 'nessuna' }; return [string]$c.CarrierId }

function Test-Rules($asm) {
    $std = New-Std @(@(2, 'SDA', 0, 6.56), @(3, '- Liccardi -', 1, 4.10), @(4, 'Ritiro in sede', 0, 0))
    $none = New-Promo @()
    $t = New-Totals $asm 50 61 2
    Assert-Est 'R01' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $none, $t, 0))) -eq '3') 'si propone il vettore Predefinito anche se non e il primo'
    $noDef = New-Std @(@(2, 'SDA', 0, 6.56), @(3, 'Liccardi', 0, 4.10))
    Assert-Est 'R02' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($noDef, $none, $t, 0))) -eq '2') 'Predefinito non offerto per quel peso: il primo dell''elenco, come prima'
    $two = New-Std @(@(2, 'SDA', 0, 6.56), @(3, 'Liccardi', 1, 4.10), @(4, 'Altro', 1, 1))
    Assert-Est 'R03' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($two, $none, $t, 0))) -eq '3') 'due Predefinito: il primo dei due'
    Assert-Est 'R04' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $none, $t, 4))) -eq '4') 'la scelta gia fatta dal cliente prevale'
    Assert-Est 'R05' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $none, $t, 99))) -eq '3') 'scelta non piu offerta: torna il Predefinito'
    # promozione gestita: CostoMinimo e una soglia lorda
    $promo = New-Promo @(, @(9, 'Gratis', 0, 0, 61, 0, 30))
    Assert-Est 'R06' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $promo, $t, 0))) -eq '9') 'soglia raggiunta esattamente: vale la promozione'
    $under = New-Totals $asm 49.99 60.99 2
    Assert-Est 'R07' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $promo, $under, 0))) -eq '3') 'un centesimo sotto la soglia: vettore proposto'
    $heavy = New-Totals $asm 50 61 30.01
    Assert-Est 'R08' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $promo, $heavy, 0))) -eq '3') 'peso oltre il massimo della promozione: vettore proposto'
    Assert-Est 'R09' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $promo, $t, 2))) -eq '2') 'vettore ordinario gia scelto: resta anche con la promozione'
    $legacy = New-Promo @(, @(8, 'Promo', 1, 0, $null, 50, 30))
    Assert-Est 'R10' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $legacy, $t, 0))) -eq '8' -and (Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $legacy, $under, 0))) -eq '3') 'promozione storica: soglia sul netto'
    $perc = New-Promo @(, @(7, 'Percentuale', 0, 3, $null, 10, 30))
    Assert-Est 'R11' ((Get-ChoiceId (Call-Rule $asm 'Choose' @($std, $perc, $t, 0))) -eq 'nessuna') 'promozione a percentuale: importo non certo, nessuna stima'
    Assert-Est 'R12' ((Get-ChoiceId (Call-Rule $asm 'Choose' @((New-Std @()), $none, $t, 0))) -eq 'nessuna') 'nessun vettore offerto: nessuna stima'
    # testi e importi
    $c = Call-Rule $asm 'Choose' @($std, $none, $t, 0)
    $e = Call-Rule $asm 'Describe' @($c, $none, $t, $true, [decimal]22)
    Assert-Est 'R13' ($e.AmountText -match ' 5,00$' -and $e.DetailText -match 'Stima con Liccardi, IVA inclusa') ('IVA inclusa: ' + $e.AmountText.Substring(2) + ' - ' + $e.DetailText)
    $e = Call-Rule $asm 'Describe' @($c, $none, $t, $false, [decimal]0)
    Assert-Est 'R14' ($e.AmountText -match ' 4,10$' -and $e.DetailText -match 'IVA esclusa') 'prezzi senza IVA: importo netto'
    $far = New-Promo @(@(9, 'Gratis', 0, 0, 100, 0, 30), @(10, 'Gratis B', 0, 0, 80, 0, 1), @(11, 'Scontata', 2, 0, 70, 0, 30))
    $e = Call-Rule $asm 'Describe' @((Call-Rule $asm 'Choose' @($std, $far, $t, 0)), $far, $t, $true, [decimal]22)
    Assert-Est 'R15' ($e.GoalText -match 'Ti mancano . 39,00, IVA inclusa') ('quanto manca: solo promozioni davvero gratuite e adatte al peso: ' + ($e.GoalText -replace '[^ -~]', 'E'))
    $e = Call-Rule $asm 'Describe' @((Call-Rule $asm 'Choose' @($std, $none, $t, 4)), $none, $t, $true, [decimal]22)
    Assert-Est 'R16' ($e.AmountText -match ' 0,00$' -and $e.DetailText -match 'Ritiro in sede') 'ritiro in sede: importo zero e nome, mai "Gratis"'
    $e = Call-Rule $asm 'Describe' @((Call-Rule $asm 'Choose' @($std, $promo, $t, 0)), $promo, $t, $true, [decimal]22)
    Assert-Est 'R17' ($e.AmountText -eq 'Gratis' -and $e.GoalText -eq '') 'soglia raggiunta: Gratis e nessun "ti mancano"'
    # peso assente
    $m = [Activator]::CreateInstance($asm.GetType('CartAuthoritativeReadModel'))
    $cols = @('Qnt', 'Importo', 'ImportoIvato', 'PesoRiga')
    $m.Items = New-Table $cols @(, @(1, 10, 12.2, $null)); $m.Std = $m.Items; $m.Free = New-Table $cols @(); $m.TotalNet = 10; $m.TotalGross = 12.2
    $a = @($m, $null); $r1 = Call-Rule $asm 'TryBuildTotals' $a
    $m.Items = New-Table $cols @(, @(2, 10, 12.2, 1.250)); $m.Std = $m.Items
    $a2 = @($m, $null); $r2 = Call-Rule $asm 'TryBuildTotals' $a2
    Assert-Est 'R18' (-not $r1 -and $r2 -and $a2[1].TotalWeight -eq 1.25) 'articolo senza peso: nessun totale di spedizione; peso con decimali letto esatto'
}

$ruleMutants = [ordered]@{
    'MR1' = @{ Old = 'If defaultFlags(index) Then Return index'; New = 'If defaultFlags(index) Then Return 0'; Expect = 'R01' }
    'MR2' = @{ Old = 'Return netCost * (carrierVat / 100D + 1D)'; New = 'Return netCost'; Expect = 'R13' }
    'MR3' = @{ Old = 'totals.QualifyingGross >= threshold'; New = 'totals.QualifyingGross >= 0D'; Expect = 'R07' }
    'MR4' = @{ Old = 'If bestPercent > 0D Then Return Nothing'; New = ''; Expect = 'R11' }
}
function Test-Mutant([string]$id, [string]$expect, [scriptblock]$body) {
    $f0 = $script:fail; $c0 = $script:checks
    $out = & $body 6>&1 | Out-String
    $script:fail = $f0; $script:checks = $c0
    Assert-Est $id ($out -match ('FAIL ' + [regex]::Escape($expect) + ' ')) ('mutazione presa da ' + $expect)
}

try {
    Test-Rules (Build-Rules $rulesText)
    if ($Mutants) {
        foreach ($k in $ruleMutants.Keys) {
            $mu = $ruleMutants[$k]
            if (([regex]::Matches($rulesText, [regex]::Escape($mu.Old))).Count -ne 1) { Assert-Est $k $false 'mutazione non applicabile'; continue }
            $asm = Build-Rules ($rulesText.Replace($mu.Old, $mu.New))
            Test-Mutant $k $mu.Expect { Test-Rules $asm }
        }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); $fail++ } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }

if ($RulesOnly) {
    Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
    if ($fail) { Write-Host 'CART_SHIPPING_ESTIMATE_FAIL'; exit 1 }
    Write-Host 'CART_SHIPPING_ESTIMATE_PASS'; exit 0
}

# ---------------- parte L: sito LAB ----------------
$rulesRel = 'App_Code\CartShippingRules.vb'; $jsRel = 'Public\assets\keepstore\js\checkout-ui.js'
$files = @($rulesRel, 'App_Code\CompareCommercialSnapshotHandler.vb', 'carrello.aspx', 'carrello.aspx.vb', 'cart_quantity_async.aspx.vb', $jsRel, 'Public\assets\keepstore\css\cart-ui.css')
function Read-Bytes([string]$p) { if (Test-Path -LiteralPath $p) { return , [IO.File]::ReadAllBytes($p) }; return $null }
$repoBytes = @{}; $siteBytes = @{}
foreach ($f in $files) { $repoBytes[$f] = Read-Bytes (Join-Path $root $f) }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $files -SiteRoot $SitePath)) { exit 1 }
# Lo stato da rimettere si legge solo col lucchetto preso.
foreach ($f in $files) { $siteBytes[$f] = Read-Bytes (Join-Path $SitePath $f) }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$altBase = 'https://www.webaffare.it:18843'
$company = 1
function Write-Site([string]$rel, $bytes) {
    $p = Join-Path $SitePath $rel
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }; return }
    $now = Read-Bytes $p
    if ($null -eq $now -or [Convert]::ToBase64String($now) -ne [Convert]::ToBase64String($bytes)) { [IO.File]::WriteAllBytes($p, $bytes) }
}
function Sync-Site { foreach ($f in $files) { Write-Site $f $repoBytes[$f] } }
function Write-SiteMutant([string]$rel, [string]$old, [string]$new) {
    $b = $repoBytes[$rel]; $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF)
    $text = $utf8.GetString($b).TrimStart([char]0xFEFF)
    if (([regex]::Matches($text, [regex]::Escape($old))).Count -ne 1) { throw ('mutazione non applicabile: ' + $old) }
    $n = $utf8.GetBytes($text.Replace($old, $new)); if ($bom) { $n = [byte[]](@(0xEF, 0xBB, 0xBF) + $n) }
    Write-Site $rel $n
}
function Js($b, [string]$expr) { return [string](Invoke-KsJs $b $expr) }
function Wait-Ready($b) { for ($i = 0; $i -lt 150; $i++) { try { if ((Js $b "document.readyState==='complete'") -eq 'True') { break } } catch { }; Start-Sleep -Milliseconds 200 }; Start-Sleep -Milliseconds 400 }
function Open-Page($b, [string]$path, [string]$origin = $base) { Open-KsUrl $b ($origin + $path) 300 | Out-Null; Wait-Ready $b }
function Rows($o) { $r = @($o); $i = 0; while ($i -lt $r.Count -and [string]$r[$i] -notmatch "`t") { $i++ }; if ($i -ge $r.Count - 1) { return @() }; return @($r[($i + 1)..($r.Count - 1)] | ForEach-Object { ([string]$_) -split "`n" } | Where-Object { $_ -match "`t" }) }
function Sql-Text([string]$v) { if ($v -eq 'NULL') { return 'NULL' }; return "'" + $v.Replace('\', '\\').Replace("'", "''") + "'" }

$estJs = "(function(){var e=document.querySelector('[data-ks-cart-shipping]');function t(s){var n=e&&e.querySelector(s);return n&&!n.hidden?n.textContent.replace(/\s+/g,' ').trim():'';}var q=document.querySelector('[data-ks-cart-row-id] .quantity-product');return JSON.stringify({present:!!e,shown:!!e&&!e.hidden,busy:!!e&&e.getAttribute('aria-busy')==='true',amount:t('[data-ks-cart-shipping-amount]'),detail:t('[data-ks-cart-shipping-detail]'),goal:t('[data-ks-cart-shipping-goal]'),qty:q?q.value:'',rows:document.querySelectorAll('[data-ks-cart-row-id]').length,url:location.pathname});})()"
function Read-Estimate($b) { return (ConvertFrom-Json (Js $b $estJs)) }
function Num-Of([string]$t) { $m = [regex]::Match($t, '-?[0-9.]*[0-9],[0-9]{2}'); if ($m.Success) { return $m.Value }; return '' }
$stepJs = "(function(){var g=[].slice.call(document.querySelectorAll('[id*=gvVettori] input[type=radio]')).filter(function(r){return r.checked;});if(g.length!==1)return JSON.stringify({n:g.length});var r=g[0],tr=r.closest('tr'),c=tr.querySelector('[id*=lblCosto]');return JSON.stringify({n:1,promo:r.id.indexOf('gvVettoriPromo')>=0,row:tr.textContent.replace(/\s+/g,' ').trim(),cost:c?c.textContent.replace(/\s+/g,' ').trim():''});})()"
function Enter-Account($b) {
    Open-Page $b '/login.aspx'
    if ((Js $b '!!document.querySelector("#MainContent_tbPassword")') -eq 'True') { Set-KsValue $b '#MainContent_tbUsername' $testUser; Set-KsValue $b '#MainContent_tbPassword' (Get-Secret); Invoke-KsClick $b '#MainContent_btnLogin'; Wait-Ready $b }
}
function Open-Cart($b) {
    Open-Page $b '/carrello.aspx'
    $e = Read-Estimate $b
    if ($e.rows -lt 1) { throw 'PAGINA_NON_VALIDA: carrello di prova vuoto' }
    return $e
}
# dal carrello al passo di consegna: vettore gia scelto e il suo importo
function Open-Step2($b) {
    Invoke-KsClick $b '#MainContent_btCompleta'; Start-Sleep -Seconds 2; Wait-Ready $b
    $s = ConvertFrom-Json (Js $b $stepJs)
    if ($s.n -ne 1) { throw ('PAGINA_NON_VALIDA: vettori scelti nel passo di consegna: ' + $s.n) }
    return $s
}
# Foto facoltativa del riepilogo (solo con -ShotDir)
function Save-Shot($b, [string]$name) {
    if ($ShotDir -eq '') { return }
    $null = Invoke-KsJs $b "document.querySelector('.ks-cart-subtotal-card').scrollIntoView({block:'center',behavior:'instant'});1"; Start-Sleep -Milliseconds 700
    Save-KsScreenshot $b (Join-Path $ShotDir ($name + '.png'))
}
function Same($e, $s) { return ($e.shown -and (Num-Of $e.amount) -ne '' -and (Num-Of $e.amount) -eq (Num-Of $s.cost)) }
function Set-Quantity($b, [string]$n) {
    $null = Invoke-KsJs $b ("(function(){var i=document.querySelector('[data-ks-cart-row-id=\""" + $script:rowId + "\""] .quantity-product');i.focus();i.value='" + $n + "';i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new Event('change',{bubbles:true}));window.__ksNoReload=1;return 1})()")
    for ($i = 0; $i -lt 40; $i++) { Start-Sleep -Milliseconds 400; $e = Read-Estimate $b; if (-not $e.busy -and $i -gt 3) { break } }
    return $e
}
function Set-Default([string]$id) { $null = Invoke-Sql ("UPDATE vettori SET Predefinito=IF(id=" + $id + ",1,0) WHERE AziendeId=" + $company + ";") -Write }

function Invoke-LabScenario([switch]$Short) {
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        # L1 Predefinito che non e la prima riga: carrello e passo di consegna dicono lo stesso vettore e lo stesso importo
        Set-Default $script:otherId
        Enter-Account $b
        $e1 = Open-Cart $b
        $s1 = Open-Step2 $b
        Assert-Est 'L1' ((Same $e1 $s1) -and $e1.detail.Contains($script:otherName) -and $s1.row.Contains($script:otherName)) ('Predefinito ' + $script:otherName + ': carrello ' + (Num-Of $e1.amount) + ', consegna ' + (Num-Of $s1.cost))
        # L2 quantita cambiata nella pagina: la stima cambia senza ricarica ed e quella della pagina ricaricata
        $null = Open-Cart $b
        $e2 = Set-Quantity $b '2'
        $noReload = (Js $b 'window.__ksNoReload===1') -eq 'True'
        $e3 = Open-Cart $b
        $s3 = Open-Step2 $b
        Assert-Est 'L2' ($noReload -and $e2.qty -eq '2' -and $e3.qty -eq '2' -and (Num-Of $e2.amount) -ne (Num-Of $e1.amount) -and $e2.amount -eq $e3.amount -and $e2.detail -eq $e3.detail -and (Same $e3 $s3)) ('quantita 1 -> 2: ' + (Num-Of $e1.amount) + ' -> ' + (Num-Of $e2.amount) + ' senza ricarica; ricaricata ' + (Num-Of $e3.amount) + '; consegna ' + (Num-Of $s3.cost))
        $null = Open-Cart $b; $e4 = Set-Quantity $b '1'
        Assert-Est 'L3' ((Num-Of $e4.amount) -eq (Num-Of $e1.amount)) ('quantita rimessa a 1: ' + (Num-Of $e4.amount))
        if ($Short) { return }
        # L4 nessun vettore offerto e Predefinito: la prima riga, uguale nei due punti
        Set-Default $script:hiddenId
        $e = Open-Cart $b; $s = Open-Step2 $b
        Assert-Est 'L4' ((Same $e $s) -and $s.row.Contains($script:firstName) -and $e.detail.Contains($script:firstName)) ('Predefinito non offerto: prima riga ' + $script:firstName + ', ' + (Num-Of $e.amount) + ' = ' + (Num-Of $s.cost))
        # L5/L6 promozione attiva: sotto soglia quanto manca, sopra soglia Gratis e promozione scelta nella consegna
        $null = Invoke-Sql ("UPDATE vettori SET Promo_Data_Inizio=CURDATE(), Promo_Data_Fine=CURDATE(), CostoMinimo=99999, Listini_Abilitati='1;2;3;4;5;6;7;8;9;10;' WHERE id=" + $script:promoId + ";") -Write
        $e = Open-Cart $b; Save-Shot $b 'telefono-soglia'; $s = Open-Step2 $b
        Assert-Est 'L5' ((Same $e $s) -and -not $s.promo -and $e.goal -match 'Ti mancano .*spedizione gratuita') ('sotto soglia: ' + ($e.goal -replace '[^ -~]', 'E'))
        $null = Invoke-Sql ("UPDATE vettori SET CostoMinimo=0.01 WHERE id=" + $script:promoId + ";") -Write
        $e = Open-Cart $b; $s = Open-Step2 $b
        Assert-Est 'L6' ($e.amount -eq 'Gratis' -and $e.goal -eq '' -and $s.promo -and (Num-Of $s.cost) -eq '0,00') ('soglia raggiunta: ' + $e.amount + ', promozione scelta nella consegna')
        $null = Invoke-Sql ("UPDATE vettori SET Promo_Data_Inizio='2020-01-01', Promo_Data_Fine='2020-01-02' WHERE id=" + $script:promoId + ";") -Write
        $e = Open-Cart $b
        Assert-Est 'L7' ($e.shown -and $e.amount -ne 'Gratis' -and $e.goal -eq '') 'promozione scaduta: nessuna soglia e nessun Gratis'
        # L8 scelta diversa portata fino alla conferma: tornando al carrello la stima la segue, anche dopo un cambio di quantita
        $null = Open-Step2 $b
        $null = Invoke-KsJs $b ("(function(){var r=[].filter.call(document.querySelectorAll('[id*=gvVettori] input[type=radio]'),function(x){return x.closest('tr').textContent.indexOf(" + (ConvertTo-Json $script:otherName) + ")>=0})[0];r.click();return 1})()"); Start-Sleep -Seconds 3; Wait-Ready $b
        $null = Invoke-KsJs $b "(function(){var r=[].filter.call(document.querySelectorAll('input[type=radio][id*=rbPagamento]'),function(x){return !x.disabled&&/Bonifico/i.test(x.closest('tr').textContent)})[0];r.click();return 1})()"; Start-Sleep -Seconds 3; Wait-Ready $b
        Invoke-KsClick $b '#MainContent_btnVaiConfermaOrdine'; Start-Sleep -Seconds 3; Wait-Ready $b
        $conf = (Js $b "!!document.querySelector('#MainContent_btInviaOrdine')") -eq 'True'
        $e = Open-Cart $b; $eq = Set-Quantity $b '2'; $er = Open-Cart $b; $s = Open-Step2 $b
        Assert-Est 'L8' ($conf -and $e.detail.Contains($script:otherName) -and $eq.amount -eq $er.amount -and $eq.detail -eq $er.detail -and (Same $er $s)) ('scelta del cliente ricordata: ' + $script:otherName + ' ' + (Num-Of $e.amount) + ', con 2 pezzi ' + (Num-Of $eq.amount) + ', consegna ' + (Num-Of $s.cost))
        $null = Open-Cart $b; $null = Set-Quantity $b '1'
        # L9 errore nel calcolo della stima: la quantita si salva lo stesso, la stima sparisce
        Write-SiteMutant $rulesRel 'If context Is Nothing OrElse context.Session Is Nothing Then Return Nothing' 'Throw New InvalidOperationException()'
        Enter-Account $b
        $e = Open-Cart $b; $eq = Set-Quantity $b '2'; $er = Open-Cart $b
        Assert-Est 'L9' ($e.present -and -not $e.shown -and -not $eq.shown -and $eq.qty -eq '2' -and $er.qty -eq '2') 'errore della stima: quantita salvata, nessun importo mostrato'
        Write-Site $rulesRel $repoBytes[$rulesRel]
        Enter-Account $b; $null = Open-Cart $b; $e = Set-Quantity $b '1'
        Assert-Est 'L10' ($e.shown -and (Num-Of $e.amount) -ne '') 'corretto l''errore, la stima torna'
    } catch { Assert-Est 'LX' $false ('errore dello scenario: ' + $_.Exception.Message + ' ' + $_.InvocationInfo.ScriptLineNumber) } finally { Stop-KsBrowser $b }
}

# Seconda azienda dello stesso database, visitatore senza accesso: il suo vettore, la sua tariffa.
function Invoke-SecondStore {
    $b = Start-KsBrowser -LoopbackHosts @('www.webaffare.it', 'www.taikun.it') -Width 1280 -Height 900
    try {
        Open-Page $b '/articoli.aspx?q=mouse' $altBase
        $null = Invoke-KsJs $b "(function(){var x=[].filter.call(document.querySelectorAll('button.js-ks-cart-link'),function(e){return e.offsetParent!==null})[0];if(x){x.click()};return 1})()"; Start-Sleep -Seconds 4
        Open-Page $b '/carrello.aspx' $altBase
        $e = Read-Estimate $b; Save-Shot $b 'computer-visitatore'
        $w = Get-Scalar "SELECT Descrizione AS ksval FROM vettori WHERE AziendeId=2 AND Predefinito=1 LIMIT 1;"
        Assert-Est 'L11' ($e.rows -ge 1 -and $e.shown -and (Num-Of $e.amount) -ne '' -and $e.detail.Contains($w.Trim(' ', '-'))) ('seconda azienda, visitatore: ' + (Num-Of $e.amount) + ' ' + $e.detail)
    } catch { Assert-Est 'L11' $false ('errore: ' + $_.Exception.Message) } finally { Stop-KsBrowser $b }
}

$saved = $null; $savedArt = $null
try {
    # stato di partenza, da rimettere identico
    $saved = @(Rows (Invoke-Sql "SELECT id, Predefinito, IFNULL(CAST(Promo_Data_Inizio AS CHAR),'NULL'), IFNULL(CAST(Promo_Data_Fine AS CHAR),'NULL'), IFNULL(CAST(CostoMinimo AS CHAR),'NULL'), IFNULL(Listini_Abilitati,'NULL') FROM vettori WHERE AziendeId=$company ORDER BY id;"))
    $offered = @(Rows (Invoke-Sql ("SELECT x.id, x.Descrizione FROM (SELECT DISTINCT v.id, v.Descrizione, v.Predefinito FROM vettori v JOIN vettoricosti c ON c.VettoriId=v.id WHERE v.AziendeId=$company AND v.Abilitato=1 AND v.Web=1 AND v.id>=0 AND v.Promo=0 AND c.PesoMax>=30 AND c.Soglia_Minima<=0 AND c.CostoFisso>0) x ORDER BY x.id;")))
    $script:promoId = Get-Scalar "SELECT v.id AS ksval FROM vettori v JOIN vettoricosti c ON c.VettoriId=v.id WHERE v.AziendeId=$company AND v.Promo=1 AND v.Abilitato=1 AND v.Web=1 AND c.CostoFisso=0 AND IFNULL(c.Costo_Percentuale,0)=0 AND c.PesoMax>=10 LIMIT 1;"
    if ($saved.Count -lt 3 -or $offered.Count -lt 2 -or $promoId -eq '') { throw ('dati LAB non adatti: vettori ' + $saved.Count + ', a pagamento ' + $offered.Count + ', promozione ' + $promoId) }
    $script:firstName = $offered[0].Split("`t")[1].Trim(' ', '-'); $script:otherId = $offered[1].Split("`t")[0]; $script:otherName = $offered[1].Split("`t")[1].Trim(' ', '-')
    $script:hiddenId = Get-Scalar "SELECT id AS ksval FROM vettori WHERE AziendeId=$company AND id<0 LIMIT 1;"
    Sync-Site
    Write-Host 'NOTE prima richiesta al LAB (compilazione)'
    # articolo di prova: la prima riga del carrello; peso di prova che con 2 pezzi supera la prima fascia
    $b0 = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        Enter-Account $b0; Open-Page $b0 '/carrello.aspx'
        if ((Read-Estimate $b0).rows -lt 1) {
            Open-Page $b0 '/articoli.aspx?q=mouse'
            $null = Invoke-KsJs $b0 "(function(){var x=[].filter.call(document.querySelectorAll('button.js-ks-cart-link'),function(e){return e.offsetParent!==null})[0];if(x){x.click()};return 1})()"; Start-Sleep -Seconds 4
        }
        $null = Open-Cart $b0
        $script:rowId = Js $b0 "document.querySelector('[data-ks-cart-row-id]').getAttribute('data-ks-cart-row-id')"
        $artId = Js $b0 "document.querySelector('[data-ks-cart-row-id]').getAttribute('data-ks-article-id')"
        if ($artId -notmatch '^\d+$') { throw 'articolo di prova non letto' }
        $savedArt = @(Rows (Invoke-Sql "SELECT id, IFNULL(CAST(Peso AS CHAR),'NULL') FROM articoli WHERE id=$artId;"))
        $first = Get-Scalar "SELECT MIN(c.PesoMax) AS ksval FROM vettoricosti c WHERE c.VettoriId=$otherId AND c.Soglia_Minima<=0;"
        $rest = Get-Scalar "SELECT IFNULL(SUM(a.Peso*c.Qnt),0) AS ksval FROM carrello c JOIN articoli a ON a.id=c.ArticoliId WHERE c.id<>$rowId AND c.LoginId=(SELECT LoginId FROM carrello WHERE id=$rowId);"
        $inv = [Globalization.CultureInfo]::InvariantCulture
        $w = [decimal]::Parse($first, $inv) - [decimal]::Parse($rest, $inv)
        if ($w -le 0.1) { throw ('carrello di prova troppo pesante: ' + $rest) }
        $null = Invoke-Sql ("UPDATE articoli SET Peso=" + ([Math]::Round($w * 0.9, 2)).ToString($inv) + " WHERE id=$artId;") -Write
        $null = Open-Cart $b0; $null = Set-Quantity $b0 '1'
    } finally { Stop-KsBrowser $b0 }
    Invoke-LabScenario
    Invoke-SecondStore
    if ($Mutants) {
        Write-SiteMutant $jsRel 'shippingEstimate = estimate && typeof estimate.amountText' 'var ignored = estimate && typeof estimate.amountText'
        Test-Mutant 'ML1' 'L2' { Invoke-LabScenario -Short }
        Sync-Site
        Write-SiteMutant 'carrello.aspx.vb' 'gvVettori.Rows(PreferredCarrierRowIndex())' 'gvVettori.Rows(0)'
        Test-Mutant 'ML2' 'L1' { Invoke-LabScenario -Short }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' riga ' + $_.InvocationInfo.ScriptLineNumber); $fail++ } finally {
    foreach ($f in $files) { Write-Site $f $siteBytes[$f] }
    if ($saved) {
        $sql = ''
        foreach ($r in $saved) { $c = $r.Split("`t"); $sql += 'UPDATE vettori SET Predefinito=' + (Sql-Text $c[1]) + ', Promo_Data_Inizio=' + (Sql-Text $c[2]) + ', Promo_Data_Fine=' + (Sql-Text $c[3]) + ', CostoMinimo=' + (Sql-Text $c[4]) + ', Listini_Abilitati=' + (Sql-Text $c[5]) + ' WHERE id=' + $c[0] + " AND AziendeId=$company;`n" }
        if ($savedArt) { $c = $savedArt[0].Split("`t"); $sql += 'UPDATE articoli SET Peso=' + (Sql-Text $c[1]) + ' WHERE id=' + $c[0] + ";`n" }
        $null = Invoke-Sql $sql -Write
        $after = @(Rows (Invoke-Sql "SELECT id, Predefinito, IFNULL(CAST(Promo_Data_Inizio AS CHAR),'NULL'), IFNULL(CAST(Promo_Data_Fine AS CHAR),'NULL'), IFNULL(CAST(CostoMinimo AS CHAR),'NULL'), IFNULL(Listini_Abilitati,'NULL') FROM vettori WHERE AziendeId=$company ORDER BY id;"))
        $same = (($after -join '|') -eq ($saved -join '|'))
        if ($savedArt) { $a2 = @(Rows (Invoke-Sql ("SELECT id, IFNULL(CAST(Peso AS CHAR),'NULL') FROM articoli WHERE id=" + $savedArt[0].Split("`t")[0] + ";"))); $same = $same -and ($a2[0] -eq $savedArt[0]) }
        Assert-Est 'L12' $same 'righe di prova del database LAB rimesse identiche'
    }
    Close-LabSite
}
Write-Host ('CHECKS=' + $checks + ' FAILURES=' + $fail)
if ($fail) { Write-Host 'CART_SHIPPING_ESTIMATE_FAIL'; exit 1 }
Write-Host 'CART_SHIPPING_ESTIMATE_PASS'
