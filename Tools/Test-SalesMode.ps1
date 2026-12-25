[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipLab, [switch]$SkipOrder, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# SITE-SALES-MODE-1A. A chi vende il negozio (privati, aziende, entrambi), condizioni del nuovo cliente e permesso di ordinare.
# (A) classi vere KeepStoreSalesSettings/KeepStoreSalesMode e IsOrderAllowed compilate: tipi ammessi, codici italiani, condizioni; mutanti.
# (B) sorgente: dove si controlla il permesso (prima di pagare o scrivere, mai per un pagamento gia autorizzato); mutanti.
# (C) sito LAB: registrazioni vere con le scelte lette dal database; cliente senza permesso = nessun ordine. Dati e file rimessi alla fine.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $root $rel), $utf8) -replace "`r`n", "`n") }
$fails = New-Object 'System.Collections.Generic.List[string]'
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }
$class = Read-Repo 'App_Code\KeepStoreSalesMode.vb'
$ctx = Read-Repo 'App_Code\OrderStorefrontContext.vb'
$order = Read-Repo 'ordine.aspx.vb'
$reg = Read-Repo 'registrazione.aspx.vb'

# ---------------------------------------------------------------- (A)
$harness = @'
Imports System
Module H
    Dim T() As RegistrationCustomerType = {RegistrationCustomerType.None, RegistrationCustomerType.PrivateCustomer, RegistrationCustomerType.Company, RegistrationCustomerType.PublicBody}
    Function S(v As Object, Optional pl As Object = Nothing, Optional iva As Object = Nothing, Optional o As Object = Nothing) As KeepStoreSalesSettings
        Return KeepStoreSalesMode.Create(4, 2, 1, v, pl, iva, o)
    End Function
    Function A(v As Object) As String
        Dim r As String = ""
        For Each k In T
            r &= If(S(v).Allows(k), "1", "0")
        Next
        Return r
    End Function
    Function C(x As RegistrationTerms) As String
        Return x.PriceListId & "/" & x.VatMode & "/" & x.CanOrder
    End Function
    Function P(v As Object, k As Integer, piva As String, cf As String) As String
        Return If(S(v).RegistrationProblem(T(k), piva, cf) = "", "ok", "no")
    End Function
    Sub E(name As String, got As String, want As String)
        Console.WriteLine(If(got = want, "ok|", "KO|") & name & If(got = want, "", " = " & got & " invece di " & want))
    End Sub
    Sub Main()
        E("tipi: non scelto", A(Nothing) & A(DBNull.Value) & A(0) & A(9) & A("x"), "01110111011101110111")
        E("tipi: solo privati", A(1), "0100")
        E("tipi: privati e aziende", A(2), "0111")
        E("tipi: solo aziende", A(CSByte(3)), "0011")
        E("codici validi", KeepStoreSalesMode.IsItalianBusinessCode("12345678903") & KeepStoreSalesMode.IsItalianBusinessCode("00000000018"), "TrueTrue")
        Dim bad As String = ""
        For Each x As String In {Nothing, "", "12345678901", "00000000000", "1234567890", "123456789030", "IT123456789", "1234567890A", " 2345678903", ChrW(&H661) & "2345678903"}
            bad &= If(KeepStoreSalesMode.IsItalianBusinessCode(x), "1", "0")
        Next
        E("codici non validi", bad, "0000000000")
        E("non scelto: nessun controllo nuovo", P(Nothing, 2, "123", "") & P(Nothing, 3, "", "") & P(Nothing, 0, "", ""), "okokok")
        E("solo privati: privato si, azienda no", P(1, 1, "", "") & P(1, 2, "12345678903", "") & P(1, 3, "", "12345678903"), "oknono")
        E("solo aziende: privato no", P(3, 1, "", "") & P(3, 2, "12345678903", "") & P(3, 3, "", "12345678903"), "nookok")
        E("misto: tutti", P(2, 1, "", "") & P(2, 2, " 12345678903 ", "") & P(2, 3, "", "12345678903"), "okokok")
        E("misto: tipo mancante", P(2, 0, "", ""), "no")
        E("azienda con partita IVA sbagliata o vuota", P(2, 2, "12345678901", "") & P(3, 2, "", ""), "nono")
        E("PA: codice fiscale obbligatorio anche con partita IVA", P(2, 3, "12345678903", ""), "no")
        E("PA: partita IVA sbagliata", P(2, 3, "12345678901", "12345678903"), "no")
        E("condizioni azienda", C(S(2, 6, 1, 0).TermsFor(T(2))) & " " & C(S(2, 6, 1, 0).TermsFor(T(3))), "6/1/0 6/1/0")
        E("condizioni privato mai quelle dell'azienda", C(S(2, 6, 1, 0).TermsFor(T(1))), "4/2/1")
        E("condizioni azienda non scelte o non valide", C(S(3).TermsFor(T(2))) & " " & C(S(3, 0, 3, 2).TermsFor(T(2))), "4/2/1 4/2/1")
        E("condizioni di partenza vuote", C(KeepStoreSalesMode.Create(DBNull.Value, DBNull.Value, DBNull.Value, Nothing, Nothing, Nothing, Nothing).TermsFor(T(1))), "0/2/1")
        E("permesso", OrderStorefrontContext.IsOrderAllowed(Nothing) & OrderStorefrontContext.IsOrderAllowed(DBNull.Value) & OrderStorefrontContext.IsOrderAllowed(1) & OrderStorefrontContext.IsOrderAllowed(True) & "-" &
          OrderStorefrontContext.IsOrderAllowed(0) & OrderStorefrontContext.IsOrderAllowed("0") & OrderStorefrontContext.IsOrderAllowed(CSByte(0)) & OrderStorefrontContext.IsOrderAllowed(False) & OrderStorefrontContext.IsOrderAllowed(0D), "TrueTrueTrueTrue-FalseFalseFalseFalseFalse")
    End Sub
End Module
'@
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-salesmode-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $work)
$allowed = [regex]::Match($ctx, '(?s)    Public Shared Function IsOrderAllowed\(.*?End Function').Value
$stub = "Imports System`nImports System.Globalization`nPublic NotInheritable Class OrderStorefrontContext`n" + $allowed + "`nEnd Class`n"
$mysql = Join-Path $root 'Bin\MySql.Data.dll'
function Get-Bad([string]$classText, [string]$stubText, [string]$name) {
    $d = Join-Path $work $name; [void](New-Item -ItemType Directory -Path $d)
    [IO.File]::WriteAllText((Join-Path $d 'c.vb'), $classText); [IO.File]::WriteAllText((Join-Path $d 's.vb'), $stubText); [IO.File]::WriteAllText((Join-Path $d 'h.vb'), $harness)
    foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter '*.dll' | Where-Object { $_.Name -match '^(MySql\.Data|System\.|BouncyCastle|Google\.Protobuf|K4os|ZstdSharp|Microsoft\.)' })) { Copy-Item -LiteralPath $f.FullName -Destination $d }
    $exe = Join-Path $d 'h.exe'
    $out = & (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe') /nologo /optionexplicit+ /target:exe /r:System.dll /r:System.Data.dll /r:System.Configuration.dll ('/r:' + $mysql) "/out:$exe" (Join-Path $d 'c.vb') (Join-Path $d 's.vb') (Join-Path $d 'h.vb')
    if ($LASTEXITCODE -ne 0) { throw ('non compila: ' + (($out | Select-Object -Last 4) -join ' ')) }
    $lines = @(& $exe)
    if ($name -eq 'vera') { foreach ($l in $lines) { Note ($l.StartsWith('ok|')) ('classe: ' + $l.Substring(3)) }; Note ($lines.Count -eq 19) 'classe: tutti i 19 casi eseguiti' }
    return ,@($lines | Where-Object { -not $_.StartsWith('ok|') })
}

# ---------------------------------------------------------------- (B)
function Slice([string]$t, [string]$from, [string]$to) { $i = $t.IndexOf($from, [StringComparison]::Ordinal); if ($i -lt 0) { return '' }; $j = $t.IndexOf($to, $i + 1, [StringComparison]::Ordinal); if ($j -lt 0) { return '' }; return $t.Substring($i, $j - $i) }
function Get-SourceBad([string]$o, [string]$c, [string]$r) {
    $b = @()
    $start = Slice $o 'Private Sub StartPayFirst(' "`nEnd Sub"
    $i = $start.IndexOf('If Not AccountMayOrder(identity) Then Return'); $j = $start.IndexOf('PayPalPayFirstContext.Issue(')
    if ($i -lt 0 -or $j -lt $i) { $b += 'PayPal: permesso non controllato prima di aprire il pagamento' }
    $gate = 'If Not payFirst AndAlso Not AccountMayOrder(orderIdentity) Then Exit Sub'
    $g = $o.IndexOf($gate); $order2 = @($o.IndexOf('If cardPayFirst AndAlso BancaSellaPayFirst.HasPendingPayment('), $g, $o.IndexOf('trns = conn.BeginTransaction('), $o.IndexOf('StartCardPayFirst(orderIdentity'), $o.IndexOf('New MySqlCommand("Carrello_Documento"'))
    for ($k = 0; $k -lt $order2.Count; $k++) { if ($order2[$k] -lt 0 -or ($k -gt 0 -and $order2[$k] -le $order2[$k - 1])) { $b += 'ordine e carta: permesso assente o fuori posto'; break } }
    if ([regex]::Matches($o, 'AccountMayOrder\(').Count -ne 3) { $b += 'permesso controllato anche altrove' }
    if ((Slice $o 'Private Function AccountMayOrder(' "`nEnd Function") -notmatch '(?s)CanPlaceOrder\(connection, identity\) Then Return True.*?Catch.*?ReturnToCartWithReviewMessage\(message\)\s+Return False') { $b += 'errore di lettura = si procede' }
    if ((Slice $c 'Public Shared Function VerifyAccount(' 'End Function') -match 'CanOrder') { $b += 'permesso dentro VerifyAccount' }
    if ((Slice $c 'Public Shared Function CanPlaceOrder(' 'End Function') -notmatch '(?s)vlogin WHERE id=\?loginId AND AziendeID=\?aziendaId.*If Not reader\.Read\(\) Then Return False') { $b += 'permesso senza azienda o con riga assente ammessa' }
    if ($r -match 'Session\("(CanOrder|IvaTipo|ListinoUser)"\)') { $b += 'condizioni del nuovo cliente dalla sessione' }
    return ,$b
}

try {
    [void](Get-Bad $class $stub 'vera')
    $sb = Get-SourceBad $order $ctx $reg
    foreach ($x in $sb) { Note $false ('sorgente: ' + $x) }
    if ($sb.Count -eq 0) { Note $true 'sorgente: permesso prima di pagare o scrivere, mai per un pagamento gia autorizzato; condizioni dal database' }

    if (-not $SkipMutants -and $fails.Count -eq 0) {
        $n = 0
        foreach ($m in @(
            @('non scelto trattato come privati e aziende', 'GetValueOrDefault(0),', 'GetValueOrDefault(2),'),
            @('condizioni dell''azienda anche ai privati', 'If customerType = RegistrationCustomerType.Company OrElse', 'If True OrElse customerType = RegistrationCustomerType.Company OrElse'),
            @('tipo non controllato', 'If Not Allows(customerType) Then', 'If False Then'),
            @('cifra di controllo ignorata', 'Return Not allZero AndAlso sum Mod 10 = 0', 'Return Not allZero'),
            @('PA senza codice fiscale', 'If Not KeepStoreSalesMode.IsItalianBusinessCode(If(taxCode, String.Empty).Trim()) Then', 'If False Then'))) {
            $n++
            if (-not $class.Contains($m[1])) { Note $false ('mutazione non applicabile: ' + $m[0]); continue }
            Note ((Get-Bad ($class.Replace($m[1], $m[2])) $stub ('m' + $n)).Count -gt 0) ('mutazione presa: ' + $m[0])
        }
        foreach ($m in @(
            @('ordine senza controllo del permesso', 'If Not payFirst AndAlso Not AccountMayOrder(orderIdentity) Then Exit Sub', ''),
            @('permesso chiesto anche a chi ha gia pagato con PayPal', 'If Not payFirst AndAlso Not AccountMayOrder', 'If Not AccountMayOrder'),
            @('pagamento PayPal aperto senza permesso', 'If Not AccountMayOrder(identity) Then Return', ''))) {
            Note ($order.Contains($m[1]) -and (Get-SourceBad ($order.Replace($m[1], $m[2])) $ctx $reg).Count -gt 0) ('mutazione presa: ' + $m[0])
        }
    }
} catch { Note $false ('errore: ' + $_.Exception.Message) }
finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
if ($fails.Count -gt 0) { Write-Host ('SALES_MODE FAIL (' + $fails.Count + ')'); exit 1 }
if ($SkipLab) { Write-Host 'SALES_MODE PASS (senza sito LAB)'; exit 0 }

# ---------------------------------------------------------------- (C)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
$siteFiles = @('App_Code\KeepStoreSalesMode.vb', 'App_Code\OrderStorefrontContext.vb', 'registrazione.aspx', 'registrazione.aspx.vb', 'registrazioneok.aspx', 'registrazioneok.aspx.vb', 'ordine.aspx.vb', 'carrello.aspx', 'carrello.aspx.vb', 'login.aspx.vb', 'Page.master.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
$doc = Read-Repo 'docs\PANNELLO_SITO_DB_SCRIPTS.md'
$who = (Get-Scalar "SELECT CONCAT(DATABASE(), '|', SUBSTRING_INDEX(CURRENT_USER(), '@', 1)) AS ksval;").Split('|')
function Mig([string]$k) { return [regex]::Match($doc, '(?s)## 20261225_SITE_SALES_MODE_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = '$($who[0])';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = '$($who[1])';") }
function Out-Sql([string]$sql) { return ((@(Invoke-Sql $sql -Write) | ForEach-Object { [string]$_ }) -join "`n") }
function Columns { return (Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce';") }
function Rows0 { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT_WS('/', id, AziendeId, EcommerceAbilitato, DataCreazione, DataModifica) ORDER BY id), '') AS ksval FROM aziende_ecommerce;") }
function Choose([string]$set) { $o = Out-Sql ("UPDATE aziende_ecommerce SET $set WHERE AziendeId = 1;"); if ($o -match 'ERROR') { throw ('scelta non scritta: ' + $set) } }
$mine = "SELECT id FROM utenti WHERE Email LIKE 'ks.sales.%@example.test'"
$docsOf = "SELECT id FROM documenti WHERE UtentiId IN ($mine)"
function Remove-Synthetic {
    $sql = "CREATE TEMPORARY TABLE ks_u AS $mine; CREATE TEMPORARY TABLE ks_l AS SELECT id FROM login WHERE UtentiId IN (SELECT id FROM ks_u);" +
        ' CREATE TEMPORARY TABLE ks_d AS SELECT id FROM documenti WHERE UtentiId IN (SELECT id FROM ks_u); CREATE TEMPORARY TABLE ks_r AS SELECT id FROM documentirighe WHERE DocumentiId IN (SELECT id FROM ks_d);' +
        ' DELETE FROM documentirighe_fepa WHERE DocumentirigheId IN (SELECT id FROM ks_r);'
    foreach ($t in @('documentiagenti', 'documentiplus', 'documentipie', 'controllaarrotondamento', 'documentidestinazioni', 'documentirighe')) { $sql += " DELETE FROM $t WHERE DocumentiId IN (SELECT id FROM ks_d);" }
    $sql += ' DELETE FROM documenti WHERE id IN (SELECT id FROM ks_d); DELETE FROM ordini_web_idempotenza WHERE LoginId IN (SELECT id FROM ks_l); DELETE FROM carrello WHERE LoginId IN (SELECT id FROM ks_l);' +
        ' DELETE FROM login WHERE id IN (SELECT id FROM ks_l); DELETE FROM utentirapporto WHERE UtenteId IN (SELECT id FROM ks_u); DELETE FROM utenti WHERE id IN (SELECT id FROM ks_u);' +
        " DELETE FROM utentiindirizzi WHERE UtenteId IN (SELECT id FROM ks_u); DELETE FROM logoperazioni WHERE Descrizione LIKE '%KSSALES PROVA%';"
    foreach ($t in @('newsletter_iscritti', 'newsletter_conferme')) { if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '$t';") -eq '1') { $sql += " DELETE FROM $t WHERE Email LIKE 'ks.sales.%@example.test';" } }
    $o = Out-Sql $sql
    if ($o -match 'ERROR') { $e2e.Add('pulizia: ' + [regex]::Match($o, 'ERROR[^\n]*').Value) }
}
function Totals {
    $parts = foreach ($t in @('utenti', 'login', 'utentiindirizzi', 'utentirapporto', 'documenti', 'documentirighe', 'documentipie', 'documentidestinazioni', 'documentiagenti', 'documentiplus', 'ordini_web_idempotenza')) { "'$t=', (SELECT COUNT(*) FROM $t)" }
    return (Get-Scalar ('SELECT CONCAT(' + ($parts -join ", ' ', ") + ", ' imp=', (SELECT COALESCE(SUM(Impegnata), 0) FROM articoli_giacenze)) AS ksval;"))
}
function New-Code { $b = '0' + (Get-Random -Minimum 100000000 -Maximum 999999999); $s = 0; for ($i = 0; $i -lt 10; $i++) { $d = [int][string]$b[$i]; if ($i % 2 -eq 1) { $d *= 2; if ($d -gt 9) { $d -= 9 } }; $s += $d }; return ($b + ((10 - $s % 10) % 10)) }
function Wrong([string]$c) { return $c.Substring(0, 10) + ((([int][string]$c[10]) + 1) % 10) }
function Shown([string]$html) { return (-join (@('rTipoPrivato', 'rTipoAzienda', 'rTipoPubblicaAmministrazione') | ForEach-Object { $t = [regex]::Match($html, '<input\b[^>]*value="' + $_ + '"[^>]*>').Value; if ($t -eq '') { '-' } elseif ($t -match '\bchecked\b') { 'X' } else { 'o' } })) }

# $type: '' = quello gia scelto dalla pagina; $before = istruzione eseguita prima dell'ultimo invio
function Register([string]$type, [string]$piva = '', [string]$cf = '', [scriptblock]$before = $null) {
    $tag = [Guid]::NewGuid().ToString('N').Substring(0, 8); $jar = Join-Path $tmp ($tag + '.txt')
    $p = Invoke-Http '/registrazione.aspx' $jar
    $r = [pscustomobject]@{ Tag = $tag; Status = $p.Status; Shown = (Shown $p.Body); Done = $false; Terms = ''; Body = $p.Body; Word = ''; Ok = '' }
    if ($p.Status -ne 200) { return $r }
    $pre = (Get-FieldName $p.Body 'tbCap'); $pre = $pre.Substring(0, $pre.Length - 5)
    if ($type -ne '') { $p = Invoke-Http '/registrazione.aspx' $jar (New-FullFormFile $p.Body @{ '__EVENTTARGET' = ($pre + $type); '__EVENTARGUMENT' = ''; ($pre + 'tipo') = $type }) '/registrazione.aspx' }
    $p = Invoke-Http '/registrazione.aspx' $jar (New-FullFormFile $p.Body @{ '__EVENTTARGET' = ($pre + 'tbCap'); '__EVENTARGUMENT' = ''; ($pre + 'tbCap') = '80100' }) '/registrazione.aspx'
    if ($cf -eq '' -and $type -eq 'rTipoPrivato') { $l = 'BCDFGHLMNPRSTVZ'; $cf = (-join (1..6 | ForEach-Object { $l[(Get-Random -Maximum $l.Length)] })) + '80A01F839' + $l[(Get-Random -Maximum $l.Length)] }
    $r.Word = 'Kx' + [Guid]::NewGuid().ToString('N').Substring(0, 12); $mail = 'ks.sales.' + $tag + '@example.test'
    $set = @{ 'btRegistrati' = 'REGISTRATI'; 'tbNomeCognome' = 'KSSALES PROVA'; 'tbRagioneSociale' = 'KSSALES PROVA'; 'tbCodiceFiscale' = $cf; 'tbPartitaIva' = $piva; 'tbCsdi' = 'KSTST01'; 'tbIndirizzo' = 'VIA PROVA 1'; 'tbTelefono' = '0810000000'
        'tbUsername' = ('kssales' + $tag); 'tbPassword' = $r.Word; 'tbPasswordConferma' = $r.Word; 'tbEmail' = $mail; 'tbEmailConferma' = $mail; 'cbPrivacy' = 'on'; 'cbCondizioniVendita' = 'on' }
    $post = @{}; foreach ($k in $set.Keys) { if ($k -eq 'btRegistrati' -or $p.Body.Contains('name="' + $pre + $k + '"')) { $post[$pre + $k] = $set[$k] } }
    if ($null -ne $before) { & $before }
    $x = Invoke-Http '/registrazione.aspx' $jar (New-FullFormFile $p.Body $post) '/registrazione.aspx'
    $r.Status = $x.Status; $r.Body = $x.Body
    $r.Terms = Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT_WS('/', u.Listino, u.IvaTipo, u.CanOrder)), 'nessuno') AS ksval FROM utenti u JOIN login l ON l.UtentiId = u.Id WHERE u.Email = '$mail';"
    $r.Done = ($x.Status -eq 302 -and $x.Location -match 'registrazioneok\.aspx')
    if ($r.Done) { $r.Ok = (Invoke-Http '/registrazioneok.aspx' $jar).Body }
    return $r
}
function Reg-Check($r, [string]$terms, [string]$name) { Check ($r.Done -and $r.Terms -eq $terms) ($name + ' (' + $r.Status + ', ' + $r.Terms + ')') }
function Refused($r, [string]$text, [string]$name) { Check (-not $r.Done -and $r.Terms -eq 'nessuno' -and [Net.WebUtility]::HtmlDecode($r.Body) -match $text) ($name + ' (' + $r.Status + ', ' + $r.Terms + ')') }

$cols0 = ''; $rows0 = ''; $tot0 = ''; $b = $null
try {
    $cols0 = Columns; $rows0 = Rows0
    if (@('5', '6') -notcontains $cols0 -or $rows0 -notmatch '(^|,)\d+/1/1/') { throw 'aziende_ecommerce del LAB in uno stato non previsto' }
    Remove-Synthetic; $tot0 = Totals
    foreach ($f in $siteFiles) {
        $text = [IO.File]::ReadAllText((Join-Path $root $f), $utf8)
        if ($f -eq 'registrazione.aspx.vb') {
            # il servizio esterno delle citta e sostituito da due valori fissi
            $text = $text.Replace('cityRegistry.GetCitiesFromPostcodeCode(cap)', 'KsLabCityStub("name_city", "NAPOLI")').Replace('cityRegistry.GetProvinceFromCity(citta)', 'KsLabCityStub("abbreviation", "NA")')
            $i = $text.LastIndexOf('End Class'); $text = $text.Substring(0, $i) + "Private Shared Function KsLabCityStub(ByVal col As String, ByVal v As String) As DataSet`r`nDim ds As New DataSet()`r`nDim t As DataTable = ds.Tables.Add()`r`nt.Columns.Add(col)`r`nt.Rows.Add(v)`r`nReturn ds`r`nEnd Function`r`nEnd Class`r`n"
        }
        [IO.File]::WriteAllText((Join-Path $SitePath $f), $text, $utf8)
    }
    $base0 = Get-Scalar "SELECT CONCAT_WS('/', ListinoUser, IvaTipo, CanOrder) AS ksval FROM aziende WHERE id = 1;"

    $r = Register 'rTipoPrivato'
    Check ($r.Shown -eq 'Xoo') ('L01 colonne assenti: tutti i tipi (' + $r.Shown + ')'); Reg-Check $r $base0 'L02 colonne assenti: privato come sempre'
    Check ((Out-Sql (Mig 'forward')).Contains('PANNELLO_SITO_FORWARD_OK')) 'L03 script applicato al LAB'
    Reg-Check (Register 'rTipoAzienda' (Wrong (New-Code))) $base0 'L04 niente di scelto: azienda come sempre, senza controlli nuovi'

    Choose 'VenditaA = 3, ListinoNuovaAzienda = 6, IvaNuovaAzienda = 1, OrdinaNuovaAzienda = 0'
    $code = New-Code; $r = Register '' $code
    Check ($r.Shown -eq '-Xo') ('L05 solo aziende: privato assente, azienda gia scelta (' + $r.Shown + ')'); Reg-Check $r '6/1/0' 'L06 solo aziende: condizioni delle aziende'
    Check ($r.Ok -match 'via libera' -and $r.Ok -match 'content="12; url=') 'L07 conferma: dice che serve il via libera'
    Refused (Register '' (Wrong (New-Code))) 'partita IVA non \S+ corretta' 'L08 partita IVA sbagliata: nessun cliente'
    Refused (Register '' '') 'Campo Obbligatorio|partita IVA non' 'L09 azienda senza partita IVA: nessun cliente'
    Reg-Check (Register 'rTipoPubblicaAmministrazione' '' (New-Code)) '6/1/0' 'L10 Pubblica Amministrazione con il codice fiscale'
    Choose 'VenditaA = 2'
    Refused (Register 'rTipoPrivato' '' '' { Choose 'VenditaA = 3' }) 'solo le aziende e la Pubblica Amministrazione' 'L11 privato inviato dopo il cambio a solo aziende: nessun cliente'
    Choose 'VenditaA = 1'
    $r = Register 'rTipoPrivato'
    Check ($r.Shown -eq 'X--') ('L12 solo privati: solo il privato (' + $r.Shown + ')'); Reg-Check $r $base0 'L13 solo privati: condizioni dei privati'
    Choose 'VenditaA = 2'
    Reg-Check (Register 'rTipoAzienda' (New-Code)) '6/1/0' 'L14 misto: azienda con le sue condizioni'
    $buyer = Register 'rTipoPrivato'
    Check ($buyer.Shown -eq 'Xoo' -and $buyer.Ok -notmatch 'via libera') 'L15 misto: tutti i tipi, il privato non aspetta nessun via libera'; Reg-Check $buyer $base0 'L16 misto: privato con le condizioni dei privati'

    if (-not $SkipOrder) {
        $user = "(SELECT UtentiId FROM login WHERE UserName = 'kssales$($buyer.Tag)')"
        function Allow([int]$v) { $o = Out-Sql "UPDATE utenti SET CanOrder = $v WHERE id = $user;"; if ($o -match 'ERROR') { throw 'permesso non scritto' } }
        function Documents { return (Get-Scalar "SELECT CONCAT((SELECT COUNT(*) FROM documenti WHERE UtentiId = $user), '/', (SELECT COUNT(*) FROM ordini_web_idempotenza WHERE LoginId = (SELECT id FROM login WHERE UserName = 'kssales$($buyer.Tag)'))) AS ksval;") }
        function Page-Text { return ((Get-KsText $b 'body') -replace '\s+', ' ') }
        function To-Confirm { Open-KsUrl $b ($base + '/carrello.aspx'); Invoke-KsClick $b '#MainContent_btCompleta'; Start-Sleep -Seconds 3
            $null = Invoke-KsJs $b '(function(){var r=[].filter.call(document.querySelectorAll("input[type=radio][id*=rbPagamento]"),function(e){return /Bonifico/.test((e.closest("tr")||e.parentNode).textContent);})[0];if(r){r.click();}return 1;})()'; Start-Sleep -Seconds 4
            Invoke-KsClick $b '#MainContent_btnVaiConfermaOrdine'; Start-Sleep -Seconds 3
            $null = Invoke-KsJs $b '(function(){var c=document.getElementById("chkTermsConsent");if(c&&!c.checked){c.click();}return 1;})()' }
        $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 430 -Height 900 -Mobile
        Open-KsUrl $b ($base + '/login.aspx'); Set-KsValue $b '#MainContent_tbUsername' ('kssales' + $buyer.Tag); Set-KsValue $b '#MainContent_tbPassword' $buyer.Word; Invoke-KsClick $b '#MainContent_btnLogin'
        Open-KsUrl $b ($base + '/articoli.aspx?q=mouse'); Invoke-KsClick $b 'button.js-ks-cart-link' -NoWait; Start-Sleep -Seconds 4
        To-Confirm
        Allow 0
        Invoke-KsClick $b '#MainContent_btInviaOrdine'
        $t = Page-Text
        Check ($t -match 'non \S+ ancora abilitato a ordinare' -and $t -notmatch 'Ordine inviato' -and (Documents) -eq '0/0') ('L20 permesso tolto a carrello aperto: nessun ordine (' + (Documents) + ')')
        Open-KsUrl $b ($base + '/carrello.aspx')
        Check (-not (Invoke-KsJs $b '!!document.querySelector("#MainContent_btCompleta")') -and (Page-Text) -match 'Il carrello resta salvato') 'L21 carrello: lo dice e non propone di completare'
        Allow 1
        To-Confirm
        Invoke-KsClick $b '#MainContent_btInviaOrdine'
        Check ((Page-Text) -match 'Ordine inviato' -and (Documents) -eq '1/1') ('L22 permesso ridato, stesso accesso: ordine creato (' + (Documents) + ')')
    }
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione') }
finally {
    if ($b) { try { Stop-KsBrowser $b } catch { } }
    foreach ($f in $siteFiles) { try { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } } catch { $e2e.Add('file del sito ' + $f) } }
    try {
        if ($tot0 -ne '') {
            # la merce impegnata dall'ordine di prova torna libera prima di togliere le righe
            $null = Out-Sql ("UPDATE articoli_giacenze g JOIN (SELECT r.MagazziniId m, r.ArticoliId a, r.TCid t, SUM(r.Qnt) q FROM documentirighe r WHERE r.DocumentiId IN ($docsOf) GROUP BY 1, 2, 3) x ON x.m = g.MagazziniId AND x.a = g.ArticoliId AND x.t = g.TCId SET g.Impegnata = g.Impegnata - x.q;")
            Remove-Synthetic
        }
        if ($cols0 -ne '' -and $cols0 -ne '12' -and (Columns) -eq '12') { $null = Out-Sql ("UPDATE aziende_ecommerce SET VenditaA = NULL, ListinoNuovaAzienda = NULL, IvaNuovaAzienda = NULL, OrdinaNuovaAzienda = NULL WHERE AziendeId = 1; SET @KeepStoreConfirmPannelloRollback = 1;`n" + (Mig 'rollback')) }
        if ($cols0 -eq '5' -and (Columns) -eq '6') { $null = Out-Sql 'ALTER TABLE aziende_ecommerce DROP COLUMN ColoreAccento;' }
        if ($rows0 -ne '') { $d = [regex]::Match($rows0, '(?:^|,)\d+/1/1/[^/]*/([^,]*)').Groups[1].Value; $null = Out-Sql "UPDATE aziende_ecommerce SET DataModifica = '$d' WHERE AziendeId = 1;" }
        Check ((Columns) -eq $cols0 -and (Rows0) -eq $rows0) 'L98 tabella delle impostazioni come prima'
        $tot1 = Totals
        Check ($tot0 -eq $tot1) ('L99 clienti, ordini e merce impegnata come prima' + $(if ($tot0 -ne $tot1) { ': ' + $tot0 + ' -> ' + $tot1 } else { '' }))
    } catch { Write-Host ('  FAIL ripristino: ' + $_.Exception.Message); $e2e.Add('ripristino') }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('SALES_MODE FAIL: ' + ($e2e -join '; ')); exit 1 }
Write-Host 'SALES_MODE PASS'
