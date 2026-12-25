[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SourceOnly, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# MISSING-PARAM-PAGES-1A. (1) la ricerca da telefono senza testo e la conferma della newsletter senza codice non vanno nella pagina di errore (HTTP sul sito
# LAB); (2) la quantita con decimali nella mail d'ordine resta giusta (funzione vera compilata, lingua it-IT ed en-US); (3) nome ed e-mail del cliente
# non sono nell'indirizzo di avvio della carta. Nessun ordine, nessuna mail, nessuna scrittura sul database. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$bad = New-Object Collections.Generic.List[string]
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $bad.Add($name) } }
function Read-Src([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel)).Replace("`r`n", "`n") }
function Edit-Src([string]$text, [string]$from, [string]$to) { if (-not $text.Contains($from)) { throw ('MUTATION_NOT_APPLIED ' + $from) }; return $text.Replace($from, $to) }

# ---- quantita nella mail d'ordine -------------------------------------------------------------------------------------------------------------------
$n = 0
# $source = file con le funzioni, $caller = file con la riga che compone la quantita (mail d'ordine e riepilogo della conferma)
function Get-QuantityFailures([string]$source, [string]$caller) {
    $script:n++
    $fn = [regex]::Match($source, '(?ms)^    Public Shared Function FormatQuantity\(.*?^    End Function')
    $call = [regex]::Match($caller, '(?m)^\s*(?:emailLine|line)\.Quantity = (.+)$')
    if (-not $fn.Success -or -not $call.Success) { throw 'FORMAT_QUANTITY_NOT_FOUND' }
    $db = [regex]::Match($source, '(?ms)^    Public Shared Function DbText\(.*?^    End Function').Value
    $expr = $call.Groups[1].Value.Trim()
    $code = "Option Strict Off`nImports System`nImports System.Data`nImports System.Globalization`nPublic Class Qty$($script:n)`n" + $fn.Value + "`n" + $db +
        "`n    Public Shared Function Line(ByVal drRighe As IDataRecord) As String`n        Return " + $expr + "`n    End Function`nEnd Class`n"
    $types = @(Add-Type -TypeDefinition $code -Language VisualBasic -ReferencedAssemblies 'System.Data', 'System.Xml' -PassThru)
    $type = @($types | Where-Object { $_.Name -eq ('Qty' + $script:n) })[0]
    $f = New-Object Collections.Generic.List[string]
    $old = [Threading.Thread]::CurrentThread.CurrentCulture
    try {
        foreach ($lang in @('it-IT', 'en-US')) {
            foreach ($c in @(@([double]1.5, '1,5'), @([double]2, '2'), @([double]0, '0'), @([double]-1.5, '-1,5'), @([double]1000.25, '1000,25'), @([double]0.00001, '0,00001'), @([double]0.00015, '0,00015'), @([decimal]2.75, '2,75'), @([int]3, '3'), @([DBNull]::Value, ''))) {
                $t = New-Object Data.DataTable; $colType = if ($c[0] -is [DBNull]) { [double] } else { $c[0].GetType() }
                $null = $t.Columns.Add('qnt', $colType); $null = $t.Rows.Add(@(, $c[0])); $r = $t.CreateDataReader(); $null = $r.Read()
                [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($lang)
                $got = $type::Line($r)
                [Threading.Thread]::CurrentThread.CurrentCulture = $old
                if ($got -cne $c[1]) { $f.Add($lang + ' atteso ' + $c[1] + ' avuto ' + $got) }
            }
        }
    } finally { [Threading.Thread]::CurrentThread.CurrentCulture = $old }
    return $f.ToArray()
}
$mail = Read-Src 'App_Code/OrderConfirmationEmail.vb'
$order = Read-Src 'ordine.aspx.vb'
$q = @(Get-QuantityFailures $mail $mail) + @(Get-QuantityFailures $mail $order)
foreach ($x in $q) { Write-Host ('       ' + $x) }
Note ($q.Count -eq 0) 'Q01 quantita della mail e del riepilogo di conferma: 1,5 resta 1,5 in tutte le lingue; interi, zero e vuoti come prima'

# ---- indirizzo di avvio della carta -----------------------------------------------------------------------------------------------------------------
function Get-AddressFailures([string]$source) {
    $f = New-Object Collections.Generic.List[string]
    $m = [regex]::Matches($source, '(?s)redirect = ("/bancasella\.aspx\?currency=".*?)\n\s*PayPalWebLaunchContext')
    if ($m.Count -ne 1) { return @('indirizzo di avvio trovato ' + $m.Count + ' volte') }
    $a = $m[0].Groups[1].Value
    if ($a -match '(?i)buyer|mail|Nome|Session') { $f.Add('dati del cliente nell''indirizzo') }
    foreach ($k in @('currency=" & currency', 'amount=" & amount', 'shopTransactionId=" & shopTransactionId', 'iddocumento=" & idDocumento')) { if (-not $a.Contains($k)) { $f.Add('manca ' + $k) } }
    if (-not $source.Contains('PayPalWebLaunchContext.Issue(HttpContext.Current, id, orderIdentity, checkoutRequestId, "SELLA", amountVal)')) { $f.Add('contesto di lancio cambiato') }
    if ($a.TrimEnd().EndsWith('&') -or $source -match '\bbuyer(Name|Email)\b') { $f.Add('resti delle variabili tolte') }
    return $f.ToArray()
}
$a = @(Get-AddressFailures $order)
foreach ($x in $a) { Write-Host ('       ' + $x) }
Note ($a.Count -eq 0) 'A01 indirizzo di avvio della carta senza nome ed e-mail; valuta, importo, riferimento e documento presenti'

if ($bad.Count -eq 0 -and -not $SkipMutants) {
    foreach ($c in @(@('mail', $mail), @('conferma', $order))) {
        $r = @(Get-QuantityFailures $mail (Edit-Src $c[1] 'FormatQuantity(drRighe.Item("qnt"))' 'FormatQuantity(DbText(drRighe, "qnt"))'))
        Note ($r.Count -gt 0) ('MUTANTE M1 quantita riletta dal testo, ' + $c[0] + ', preso (' + $r.Count + ')')
    }
    $r = @(Get-AddressFailures (Edit-Src $order '"&iddocumento=" & idDocumento' '"&iddocumento=" & idDocumento & "&buyeremail=" & Session("LoginEmail")'))
    Note ($r.Count -gt 0) ('MUTANTE M2 e-mail di nuovo nell''indirizzo preso (' + $r.Count + ')')
}
if ($SourceOnly) { if ($bad.Count -gt 0) { Write-Host ('MISSING_PARAM_PAGES FAIL: ' + $bad.Count); exit 1 }; Write-Host 'MISSING_PARAM_PAGES PASS (solo sorgente)'; exit 0 }

# ---- pagine sul sito LAB ----------------------------------------------------------------------------------------------------------------------------
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$siteFiles = @('Public/ui/controls/SiteHeader.ascx.vb', 'newsletter-conferma.aspx.vb')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}; $repo = @{}
foreach ($f in $siteFiles) { $original[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)); $repo[$f] = [IO.File]::ReadAllBytes((Join-Path $root $f)) }
$jar = Join-Path $tmp 'anon.txt'
$token = ([Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')).Substring(0, 43)
$invalid = 'Il link di conferma non e valido o e scaduto'
function Get-Where($r) { return ([string]$r.Status + ' ' + ($r.Location -replace '^https://[^/]+', '')) }
function Get-SearchFailures {
    $f = New-Object Collections.Generic.List[string]
    $cases = @(
        @('ricerca senza alcun campo', '', '302 /articoli.aspx'),
        @('campo senza uguale', ('&' + $textName), '302 /articoli.aspx'),
        @('campo vuoto', ('&' + $textName + '='), '302 /articoli.aspx'),
        @('campo di soli spazi', ('&' + $textName + '=%20%20'), '302 /articoli.aspx'),
        @('testo', ('&' + $textName + '=mouse'), '302 /articoli.aspx?q=mouse'),
        @('testo con segni', ('&' + $textName + '=a%2Bb%26c'), '302 /articoli.aspx?q=a%2bb%26c'),
        @('testo lungo', ('&' + $textName + '=' + ('x' * 81)), ('302 /articoli.aspx?q=' + ('x' * 80))),
        @('reparto inventato senza testo', ('&' + $scopeName + '=inventato'), '302 /articoli.aspx'),
        @('campo ripetuto', ('&' + $textName + '=mouse&' + $textName + '=usb'), '302 /articoli.aspx?q=mouse%2cusb'),
        @('reparto senza testo', ('&' + $scopeName + '=' + [Uri]::EscapeDataString($scope)), ('302 /' + $scope))
    )
    foreach ($c in $cases) { $got = Get-Where (Invoke-Http ('/articoli.aspx?ksms=1' + $c[1]) $jar); if ($got -ne $c[2]) { $f.Add($c[0] + ': ' + ($got -replace '\?aspxerrorpath.*$', '')) } }
    return $f.ToArray()
}
function Get-NewsletterFailures {
    $f = New-Object Collections.Generic.List[string]
    foreach ($p in @('', '?c', '?c=', '?c=prova', '?esito=altro', '?utm_source=x')) {
        $r = Invoke-Http ('/newsletter-conferma.aspx' + $p) $jar
        if ($r.Status -ne 200 -or -not $r.Body.Contains($invalid)) { $f.Add('newsletter ' + $p + ': ' + $r.Status) }
    }
    foreach ($p in @('ok', 'gia')) { $r = Invoke-Http ('/newsletter-conferma.aspx?esito=' + $p) $jar; if ($r.Status -ne 200 -or -not $r.Body.Contains('alert-success')) { $f.Add('newsletter esito=' + $p) } }
    # codice ben formato ma inventato: solo il pulsante, nessuna scrittura; poi il pulsante premuto dopo aver perso il codice nell'indirizzo
    $r = Invoke-Http ('/newsletter-conferma.aspx?c=' + $token) $jar
    $button = Get-FieldName $r.Body 'btnConfirm'
    if ($r.Status -ne 200 -or $r.Body.Contains($invalid) -or $button -eq '') { $f.Add('newsletter con codice: pulsante assente'); return $f.ToArray() }
    $form = New-FormFile $r.Body @{ $button = 'Conferma' }
    $r = Invoke-Http '/newsletter-conferma.aspx' $jar $form '/newsletter-conferma.aspx'
    if ($r.Status -ne 200 -or -not $r.Body.Contains($invalid)) { $f.Add('pulsante senza codice: ' + $r.Status) }
    return $f.ToArray()
}
function Set-Site([string]$rel, [byte[]]$bytes, [string]$warm) { [IO.File]::WriteAllBytes((Join-Path $SitePath $rel), $bytes); Start-Sleep -Seconds 2; $null = Invoke-Http $warm $jar }
try {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $repo[$f]) }
    Start-Sleep -Seconds 2
    $home1 = Invoke-Http '/articoli.aspx?q=mouse' $jar
    $textName = [Uri]::EscapeDataString((Get-FieldName $home1.Body 'tbCercaMobile'))
    $sel = [regex]::Match($home1.Body, '(?s)<select[^>]*name="([^"]*product_cat_mobile)"[^>]*>(.*?)</select>')
    $scopeName = [Uri]::EscapeDataString($sel.Groups[1].Value)
    $scope = [Net.WebUtility]::HtmlDecode([regex]::Match($sel.Groups[2].Value, 'value="([^"]*articoli\.aspx\?[^"]+)"').Groups[1].Value).TrimStart('/')
    if ($textName -eq '' -or $scopeName -eq '' -or $scope -eq '') { throw 'PHONE_FORM_NOT_FOUND' }
    $s = @(Get-SearchFailures); foreach ($x in $s) { Write-Host ('       ' + $x) }
    Note ($s.Count -eq 0) 'S01 ricerca da telefono: dieci casi, senza testo si apre il catalogo'
    $w = @(Get-NewsletterFailures); foreach ($x in $w) { Write-Host ('       ' + $x) }
    Note ($w.Count -eq 0) 'N01 conferma newsletter: dieci casi, senza codice compare il messaggio di link non valido'
    if ($bad.Count -eq 0 -and -not $SkipMutants) {
        $src = $utf8.GetString($repo[$siteFiles[0]])
        Set-Site $siteFiles[0] $utf8.GetBytes((Edit-Src $src 'If(Request.QueryString(tbCercaMobile.UniqueID), String.Empty).Trim()' 'Convert.ToString(Request.QueryString(tbCercaMobile.UniqueID)).Trim()')) '/articoli.aspx?q=mouse'
        $r = @(Get-SearchFailures); Note ($r.Count -eq 4) ('MUTANTE M3 ricerca senza guardia preso (' + $r.Count + ' casi, solo quelli senza valore)')
        Set-Site $siteFiles[0] $repo[$siteFiles[0]] '/articoli.aspx?q=mouse'
        $src = $utf8.GetString($repo[$siteFiles[1]])
        Set-Site $siteFiles[1] $utf8.GetBytes((Edit-Src $src 'If(Request.QueryString(NewsletterConfirmationService.TokenParameter), String.Empty).Trim()' 'Convert.ToString(Request.QueryString(NewsletterConfirmationService.TokenParameter)).Trim()')) '/newsletter-conferma.aspx?c=prova'
        $r = @(Get-NewsletterFailures); Note ($r.Count -eq 5) ('MUTANTE M4 newsletter senza guardia preso (' + $r.Count + ' casi, solo quelli senza valore)')
        Set-Site $siteFiles[1] $repo[$siteFiles[1]] '/newsletter-conferma.aspx?c=prova'
        Note (@(Get-SearchFailures).Count -eq 0 -and @(Get-NewsletterFailures).Count -eq 0) 'R01 col codice giusto le pagine tornano verdi'
    }
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $bad.Add('eccezione') }
finally {
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $original[$f]) }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($bad.Count -gt 0) { Write-Host ('MISSING_PARAM_PAGES FAIL: ' + $bad.Count); exit 1 }
Write-Host 'MISSING_PARAM_PAGES PASS'
exit 0
