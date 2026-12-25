# BANCASELLA-START-CONFIG-1A: card launch (bancasella.aspx) picks the right shop of the document's company and never shows technical details.
# (A) BancaSellaCallback.SelectStartLogin compiled from the real module and run on the rule table; (B) page source: selection before Consume and
# StartSellaAttempt (BANCASELLA-ATTEMPTS-1A) inside its own Try, no querystring value sent to the bank, generic messages; (C) mutations on in-memory copies. ASCII only.
param([switch]$SkipMutations)
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop') { throw 'WINDOWS_POWERSHELL_5_1_REQUIRED_FOR_CODEDOM' }
$root = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$rel) { $p = Join-Path $root $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8).Replace("`r`n", "`n") }
[void][Reflection.Assembly]::LoadFrom((Join-Path $root 'Bin\MySql.Data.dll'))

$probe = @'
Imports System
Imports System.Collections.Generic
Public Module StartProbe
    Private Function R(company As Integer, method As Integer, login As Object, active As Integer) As BancaSellaStartRow
        Return New BancaSellaStartRow With {.AziendeId = company, .PagamentiTipoId = method, .ShopLogin = If(login Is Nothing, Nothing, CStr(login)), .Attivo = active}
    End Function
    Private Function S(company As Integer, method As Integer, ParamArray rows() As BancaSellaStartRow) As String
        Dim r As String = BancaSellaCallback.SelectStartLogin(New List(Of BancaSellaStartRow)(rows), company, method)
        Return If(r Is Nothing, "<none>", r)
    End Function
    Public Function Run() As String
        Dim f As New List(Of String)()
        Dim c As Action(Of String, String, String) = Sub(name, actual, expected) If actual <> expected Then f.Add(name & " got=" & actual & " want=" & expected)
        c("A01 single matching row", S(1, 46, R(1, 46, "SHOP1", 1)), "SHOP1")
        c("A02 other company ignored", S(2, 47, R(1, 47, "SHOP1", 1)), "<none>")
        c("A03 inactive matching row refused", S(1, 46, R(1, 46, "SHOP1", 0)), "<none>")
        c("A04 inactive method row is not bypassed by another active row", S(1, 46, R(1, 46, "OLD", 0), R(1, 47, "SHOP2", 1)), "<none>")
        c("A05 no row for the method: the only active login of the company", S(2, 46, R(2, 47, "SHOP2", 1)), "SHOP2")
        c("A06 no row for the method, two active logins: refused", S(1, 50, R(1, 46, "A1", 1), R(1, 47, "B2", 1)), "<none>")
        c("A07 two active logins for the method: refused", S(1, 46, R(1, 46, "A1", 1), R(1, 46, "B2", 1)), "<none>")
        c("A08 two active logins reversed: refused", S(1, 46, R(1, 46, "B2", 1), R(1, 46, "A1", 1)), "<none>")
        c("A09 duplicate login with spaces and case counts once", S(1, 46, R(1, 46, " Shop1 ", 1), R(1, 46, "SHOP1", 1)), "Shop1")
        c("A10 inactive old row plus active new row for the method", S(1, 46, R(1, 46, "OLD", 0), R(1, 46, "NEW", 1)), "NEW")
        c("A11 reversed order", S(1, 46, R(1, 46, "NEW", 1), R(1, 46, "OLD", 0)), "NEW")
        c("A12 placeholder GESPAY refused", S(1, 46, R(1, 46, "gespay", 1)), "<none>")
        c("A13 NULL and blank login refused", S(1, 46, R(1, 46, Nothing, 1), R(1, 46, "  ", 1)), "<none>")
        c("A14 invalid characters refused", S(1, 46, R(1, 46, "SHOP*P1*", 1)), "<none>")
        c("A15 invalid row does not hide the valid one", S(1, 46, R(1, 46, "", 1), R(1, 46, "SHOP1", 1)), "SHOP1")
        c("A16 nothing configured", S(1, 46), "<none>")
        c("A17 bad ids", S(0, 46, R(0, 46, "SHOP1", 1)), "<none>")
        c("A18 fallback ignores inactive rows of other methods", S(2, 46, R(2, 47, "SHOP2", 1), R(2, 48, "OLD", 0)), "SHOP2")
        c("A19 footer K09 twin: method row wins over an inactive row of another method", S(1, 46, R(1, 46, "LOGIN1", 1), R(1, 47, "", 0)), "LOGIN1")
        c("A20 footer K17 twin: method row wins over an active login of another method", S(1, 46, R(1, 46, "LOGIN1", 1), R(1, 47, "LOGIN2", 1)), "LOGIN1")
        Return String.Join("|", f)
    End Function
End Module
'@

function Test-All([string]$module, [string]$page) {
    $fail = New-Object Collections.Generic.List[string]
    $p = New-Object CodeDom.Compiler.CompilerParameters
    $p.GenerateInMemory = $true
    foreach ($ref in 'System.dll', 'System.Data.dll', 'System.Xml.dll', 'System.Core.dll') { [void]$p.ReferencedAssemblies.Add($ref) }
    [void]$p.ReferencedAssemblies.Add((Join-Path $root 'Bin\MySql.Data.dll'))
    $res = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($module, (Read-Repo 'App_Code/KeepStoreRemotePayment.vb'), $probe))
    if ($res.Errors.HasErrors) { $fail.Add('A00 does not compile: ' + (($res.Errors | Where-Object { -not $_.IsWarning } | Select-Object -First 2 | ForEach-Object { $_.ErrorText }) -join '; ')) }
    else {
        $out = [string]$res.CompiledAssembly.GetType('StartProbe').GetMethod('Run').Invoke($null, @())
        if ($out.Length -gt 0) { foreach ($x in $out.Split('|')) { $fail.Add($x) } }
    }
    # (B) page
    $iSel = $page.IndexOf('BancaSellaCallback.SelectStartLogin(BancaSellaCallback.LoadStartRows(connectionString, owner.CompanyId), owner.CompanyId, document.PagamentiTipoId)')
    $iCon = $page.IndexOf('PayPalWebLaunchContext.Consume(')
    $iMark = $page.IndexOf('KeepStoreRemotePaymentStore.StartSellaAttempt(')
    if (-not ($iSel -gt 0 -and $iCon -gt $iSel -and $iMark -gt $iCon)) { $fail.Add('B01 order: selection < Consume < StartSellaAttempt') }
    $sel = if ($iSel -gt 0 -and $iCon -gt $iSel) { $page.Substring(0, $iCon) } else { '' }
    $tryAt = $sel.LastIndexOf('        Try'); if ($tryAt -lt 0 -or $tryAt -gt $iSel -or $sel.Substring($iSel) -notmatch 'Catch ex As Exception\s+KeepStoreLog\.\[Error\]\("bancasella"') { $fail.Add('B02 selection inside its own Try with log') }
    if ($page -match 'bancasella_impostazioni_azienda|ExecuteQueryGetDataReader|rows\(0\)') { $fail.Add('B03 old company-only configuration read still present') }
    $enc = $page.Substring([Math]::Max(0, $page.IndexOf('objCrypt.Encrypt(')))
    $enc = $enc.Substring(0, [Math]::Max(0, $enc.IndexOf('.OuterXml')))
    if ($enc -notmatch '^objCrypt\.Encrypt\(\s+shopLogin,\s+CurrencyEuro,\s+amount,\s+expectedShopTransaction,') { $fail.Add('B04 Encrypt uses checked values') }
    if ($page -notmatch 'Dim sentAmount As Decimal = Math\.Round\(requestedAmount, 2, MidpointRounding\.AwayFromZero\)' -or $page -notmatch 'Dim amount As String = sentAmount\.ToString\("0\.00", CultureInfo\.InvariantCulture\)' -or $page -notmatch 'Dim customInfo As String = "iddocumento=" & iddocumento & "\*P1\*sito=" & site & "\*P1\*tentativo=" & attemptId\.ToString\(CultureInfo\.InvariantCulture\)') { $fail.Add('B05 amount and customInfo from checked values and the attempt') }
    # B10 (BANCASELLA-ATTEMPTS-1A): the attempt stores exactly what is sent, the gateway is called only with an attempt, the release is by attempt id
    if ($page -notmatch 'attemptId = KeepStoreRemotePaymentStore\.StartSellaAttempt\(documentId, owner\.UtentiId, owner\.CompanyId, shopLogin, sentAmount, CurrencyEuro\)\s+If attemptId <= 0 Then\s+result = "[^"\r\n]+"\s+Exit Sub\s+End If\s+Dim customInfo') { $fail.Add('B10 no launch without an attempt, attempt = sent values') }
    if ($page -notmatch 'If attemptId > 0 AndAlso Not sellaRedirected Then KeepStoreRemotePaymentStore\.ReleaseSellaAttempt\(attemptId, documentId, owner\.UtentiId, owner\.CompanyId\)') { $fail.Add('B10 release by attempt id') }
    if ($page -match 'MarkSellaStarted|ReleaseSellaStart') { $fail.Add('B10 old text-only claim still used') }
    if ($page -match 'QueryString\("(sitoWeb|buyerName|buyerEmail)"\)' -or $page -match '\(Request\.QueryString\("(amount|currency|shopTransactionId|idDocumento)"\) & ""\)') { $fail.Add('B06 raw querystring values reused') }
    if ($page -notmatch 'BancaSellaCallback\.ChooseReturnHost\(Request\.Url\.Host, hosts\)' -or $page -notmatch 'BancaSellaCallback\.ChooseReturnHost\(Convert\.ToString\(Session\("AziendaUrl"\)\), hosts\)') { $fail.Add('B07 site from request host or session, validated') }
    $allowed = @('"Pagamento non disponibile."', 'UnavailableMessage', '"Il pagamento con carta per questo ordine risulta gia avviato oppure non e disponibile ora. Se non lo hai completato potrai riprovare tra circa un''ora."')
    foreach ($m in [regex]::Matches($page, '(?m)\bresult = (.+?)(\s*:\s*Exit Sub)?\s*$')) { if ($allowed -notcontains $m.Groups[1].Value.Trim()) { $fail.Add('B08 technical detail shown to the customer: ' + $m.Groups[1].Value.Trim()) } }
    if ($page -notmatch 'If String\.IsNullOrWhiteSpace\(encryptedData\) Then') { $fail.Add('B09 empty token refused') }
    # B11 (BANCASELLA-PAYNOW-START-1A): pf is missing when an existing order is paid; the value is Nothing and no member may be read before the guard
    if ($page -notmatch 'Dim payFirstKey As String = Convert\.ToString\(Request\.QueryString\("pf"\)\)\s+If Not String\.IsNullOrEmpty\(payFirstKey\) Then\s+StartPayFirstPayment\(payFirstKey\)\s+Exit Sub\s+End If' -or $page -match 'payFirstKey\.') { $fail.Add('B11 missing pf handled before any use') }
    return $fail
}

$module = Read-Repo 'App_Code/BancaSellaCallback.vb'
$page = Read-Repo 'bancasella.aspx.vb'
$f = Test-All $module $page
if ($f.Count -gt 0) { $f | Select-Object -First 25 | ForEach-Object { Write-Host ('FAIL ' + $_) }; Write-Host ('RESULT=FAIL ' + $f.Count); exit 1 }
Write-Host 'PASS real sources'
if (-not $SkipMutations) {
    function Invoke-Mutation([string]$name, [string]$target, [string]$old, [string]$new) {
        $m = $module; $pg = $page
        if ($target -eq 'module') { if (-not $m.Contains($old)) { throw ('MUTATION_NOT_APPLIED ' + $name) }; $m = $m.Replace($old, $new) }
        else { if (-not $pg.Contains($old)) { throw ('MUTATION_NOT_APPLIED ' + $name) }; $pg = $pg.Replace($old, $new) }
        if ((Test-All $m $pg).Count -eq 0) { throw ('MUTATION_NOT_DETECTED ' + $name) }
        Write-Host ('PASS MUTATION_DETECTED ' + $name)
    }
    Invoke-Mutation 'M1 no company filter' 'module' 'If row Is Nothing OrElse row.AziendeId <> companyId Then Continue For' 'If row Is Nothing Then Continue For'
    Invoke-Mutation 'M2 inactive rows used' 'module' 'If row.Attivo <> 1 Then Continue For' 'If row.Attivo < 0 Then Continue For'
    Invoke-Mutation 'M3 first row on ambiguity' 'module' 'If methodLogins.Count = 1 Then Return methodLogins(0)' 'If methodLogins.Count >= 1 Then Return methodLogins(0)'
    Invoke-Mutation 'M4 fallback despite a row for the method' 'module' 'If hasMethodRow Then Return Nothing' 'If hasMethodRow AndAlso methodLogins.Count > 1 Then Return Nothing'
    Invoke-Mutation 'M5 placeholder accepted' 'module' 'If String.Equals(value, "GESPAY", StringComparison.OrdinalIgnoreCase) Then Return False' 'If value Is Nothing Then Return False'
    Invoke-Mutation 'M6 site from the querystring' 'page' 'BancaSellaCallback.ChooseReturnHost(Request.Url.Host, hosts)' 'BancaSellaCallback.ChooseReturnHost(Convert.ToString(Request.QueryString("sitoWeb")), hosts)'
    Invoke-Mutation 'M7 exception text shown' 'page' 'result = UnavailableMessage' 'result = UnavailableMessage & ex.Message'
    Invoke-Mutation 'M8 attempt not sent to the bank' 'page' ' & "*P1*tentativo=" & attemptId.ToString(CultureInfo.InvariantCulture)' ''
    Invoke-Mutation 'M9 attempt stores another amount' 'page' 'shopLogin, sentAmount, CurrencyEuro)' 'shopLogin, requestedAmount, CurrencyEuro)'
    Invoke-Mutation 'M10 launch without an attempt' 'page' 'If attemptId <= 0 Then' 'If attemptId < -1 Then'
    Invoke-Mutation 'M11 attempt never released' 'page' 'If attemptId > 0 AndAlso Not sellaRedirected Then KeepStoreRemotePaymentStore.ReleaseSellaAttempt(attemptId, documentId, owner.UtentiId, owner.CompanyId)' ''
    Invoke-Mutation 'M12 missing pf read without a guard' 'page' 'If Not String.IsNullOrEmpty(payFirstKey) Then' 'If payFirstKey.Length > 0 Then'
}
Write-Host 'RESULT=PASS'
exit 0
