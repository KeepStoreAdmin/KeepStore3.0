[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipLab, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# SITE-HIDDEN-PRICES-1A. Prezzi visibili solo dopo l'accesso (aziende_ecommerce.PrezziSoloDopoAccesso, TestoPrezziNascosti).
# (A) lettore vero compilato con un orologio e un database finti: colonne o tabella assenti, guasti con e senza una lettura buona, azienda non risolta; mutanti.
# (B) sorgente: OGNI pagina del sito sta in uno dei due elenchi (letta dalla prova, oppure esclusa con il motivo): una pagina nuova fa fallire la prova.
# (C) sito LAB: ad opzione spenta il visitatore riceve importi (la ricerca li trova); ad opzione accesa, nelle stesse risposte, nessun importo in nessuna forma
#     (testo, attributi, JSON, dati per i motori, pixel, __VIEWSTATE); chi accede li vede e ritrova il carrello. Dati e tabella rimessi alla fine.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $root $rel), $utf8) -replace "`r`n", "`n") }
$fails = New-Object 'System.Collections.Generic.List[string]'
function Note([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }

# ---------------------------------------------------------------- (B)
# Escluse dalla lettura: mai chiamare pagamenti veri, mai scrivere con una GET, e le aree ferme per decisione del PO.
$skipPages = @{
    'bancasella.aspx' = 'pagamento'; 'bancasella/comunication.aspx' = 'pagamento'; 'bancasella/responseclient.aspx' = 'pagamento'; 'pagamento.aspx' = 'pagamento'
    'paypalcheckout.aspx' = 'pagamento'; 'paypalpay.aspx' = 'pagamento'; 'paypalrecheck.aspx' = 'pagamento'; 'paypalreturn.aspx' = 'pagamento'; 'paypalwebhook.aspx' = 'pagamento'
    'banner-click.ashx' = 'conta un clic'; 'click.aspx' = 'conta un clic'; 'invito-accesso.ashx' = 'collegamento personale'; 'posta-negozio.ashx' = 'casella del negozio'; 'controllo-pagamenti.ashx' = 'controlla i pagamenti fermi'; 'posta-recessi.ashx' = 'spedisce le e-mail dei resi'; 'logout.aspx' = 'chiude la sessione'
    'coupon.aspx' = 'fermo PO'; 'coupon_dettagli.aspx' = 'fermo PO'; 'coupon_esito_acquisto.aspx' = 'fermo PO'; 'coupon_opzioni.aspx' = 'fermo PO'; 'coupon_stampa.aspx' = 'fermo PO'
    'coupon_utente.aspx' = 'fermo PO'; 'lista_coupon.aspx' = 'fermo PO'; 'ordine_coupon.aspx' = 'fermo PO'; 'carrello_groupon.aspx' = 'fermo PO'; 'ok_groupon.aspx' = 'fermo PO'
    'consent.aspx' = 'registra il consenso'; 'newsletter-conferma.aspx' = 'collegamento personale'; 'resetpassword.aspx' = 'collegamento personale'
}
$pages = @(& git -C $root ls-files '*.aspx' '*.ashx' '*.asmx' | ForEach-Object { $_.ToLowerInvariant() } | Where-Object { $_ -notmatch '^(tools|tests|docs|database )' })
$scanPages = @($pages | Where-Object { -not $skipPages.ContainsKey($_) })
Note ($pages.Count -gt 80 -and @($skipPages.Keys | Where-Object { $pages -notcontains $_ }).Count -eq 0) ('B01 ogni pagina esclusa esiste ancora; pagine lette ' + $scanPages.Count + ' su ' + $pages.Count)

# ---------------------------------------------------------------- (A)
$harness = @'
Imports System
Imports System.Collections.Generic
Imports System.Web
Imports MySql.Data.MySqlClient
Public Class StorefrontSeoTenantIdentity
    Public CompanyId As Integer
End Class
Public Class StorefrontSeoTenantContext
    Public Shared Function ConfiguredDatabaseScopeKey() As String
        Return "x"
    End Function
    Public Shared Function Resolve(c As HttpContext) As StorefrontSeoTenantIdentity
        Return Nothing
    End Function
End Class
Public Class StorefrontCanonicalHostPolicy
    Public Shared Function NormalizeHost(h As String) As String
        Return h
    End Function
End Class
Public Class PostLoginReturnUrlPolicy
    Public Shared Function BuildLoginUrl(c As HttpContext, u As Object) As String
        Return "L:" & CStr(u)
    End Function
End Class
Module H
    Dim T0 As New DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc)
    Dim Reads As Integer
    Function Err(n As Integer) As Exception
        Dim c = GetType(MySqlException).GetConstructor(Reflection.BindingFlags.NonPublic Or Reflection.BindingFlags.Instance, Nothing, New Type() {GetType(String), GetType(Integer)}, Nothing)
        Return DirectCast(c.Invoke(New Object() {"x", n}), Exception)
    End Function
    Function Ok(ParamArray v() As Object) As Func(Of Boolean, Dictionary(Of Integer, String))
        Dim d As New Dictionary(Of Integer, String)()
        For i As Integer = 0 To v.Length - 2 Step 2
            d(CInt(v(i))) = CStr(v(i + 1))
        Next
        Return Function(w) Counted(d)
    End Function
    Function Counted(d As Dictionary(Of Integer, String)) As Dictionary(Of Integer, String)
        Reads += 1
        Return d
    End Function
    Function Bad(n As Integer, Optional onlyWithText As Boolean = False) As Func(Of Boolean, Dictionary(Of Integer, String))
        Return Function(w) Fail(n, onlyWithText, w)
    End Function
    Function Fail(n As Integer, onlyWithText As Boolean, w As Boolean) As Dictionary(Of Integer, String)
        Reads += 1
        If onlyWithText AndAlso Not w Then Return New Dictionary(Of Integer, String)() From {{1, ""}}
        If n = 0 Then Throw New TimeoutException()
        Throw Err(n)
    End Function
    Function R(k As String, c As Integer, f As Func(Of Boolean, Dictionary(Of Integer, String)), Optional sec As Integer = 0) As String
        Return If(KeepStorePriceVisibility.TextFor(k, c, f, T0.AddSeconds(sec)), "-")
    End Function
    Sub E(name As String, got As String, want As String)
        Console.WriteLine(If(got = want, "ok|", "KO|") & name & If(got = want, "", " = " & got & " invece di " & want))
    End Sub
    Sub Main()
        Dim D As String = KeepStorePriceVisibility.DefaultText
        E("scelta accesa: la scritta dell'azienda; le altre vedono i prezzi", R("a", 1, Ok(1, " Entra ")) & "|" & R("a", 2, Ok()), "Entra|-")
        E("scritta vuota: quella predefinita", R("b", 1, Ok(1, "  ")), D)
        E("azienda non risolta: nascosto se una sola azienda nasconde", R("c", 0, Ok(3, "x")) & "|" & R("d", 0, Ok()), D & "|-")
        E("tabella o colonna della scelta assente: prezzi visibili", R("e", 1, Bad(1146)) & R("f", 1, Bad(1054)) & R("f2", 0, Bad(1146)), "---")
        E("manca solo la colonna della scritta: restano nascosti", R("g", 1, Bad(1054, True)) & "|" & R("g", 2, Bad(1054, True)), D & "|-")
        E("guasto senza una lettura buona: nascosti", R("h", 1, Bad(0)) & "|" & R("i", 1, Bad(1045)), D & "|" & D)
        E("permesso di lettura mai avuto: come se la scelta non ci fosse; tolto dopo: resta l'ultima", R("p", 1, Bad(1142)) & R("p", 1, Bad(1143)) & "|" & R("q", 1, Ok(1, "Z")) & R("q", 1, Bad(1142), 130), "--|ZZ")
        E("dopo un guasto si riprova presto", R("h", 1, Ok(), 2) & "|" & R("h", 1, Ok(), 6), D & "|-")
        E("guasto dopo una lettura buona: vale quella, per 15 minuti", R("j", 1, Ok()) & R("j", 1, Bad(0), 130) & R("j", 1, Bad(0), 890) & "|" & R("j", 1, Bad(0), 960), "---|" & D)
        E("database diversi: scelte separate", R("k1", 1, Ok(1, "A")) & R("k2", 1, Ok()), "A-")
        E("chiave del database assente: nascosti", R("", 1, Ok()), D)
        Reads = 0
        Dim z As String = R("m", 1, Ok()) & R("m", 1, Ok(1, "x"), 60) & R("m", 1, Ok(1, "x"), 121)
        E("lettura riusata per due minuti", z & Reads, "--x2")
        E("ritorno all'articolo", KeepStorePriceVisibility.LoginUrlForArticle(Nothing, 7) & "|" & KeepStorePriceVisibility.LoginUrlForArticle(Nothing, 7, 3) & "|" & KeepStorePriceVisibility.LoginUrlForArticle(Nothing, 0), "L:/articolo.aspx?id=7|L:/articolo.aspx?id=7&TCid=3|L:/articoli.aspx")
        Dim K As String = New String("A"c, 48)
        E("vetrina: chiave obbligatoria anche per il listino pubblico", KeepStoreVetrinaInterna.AllowedPriceList(0, 1, Nothing, K, True) & "" & KeepStoreVetrinaInterna.AllowedPriceList(1, 1, "x", K, True) & KeepStoreVetrinaInterna.AllowedPriceList(0, 1, K, K, True) & KeepStoreVetrinaInterna.AllowedPriceList(5, 1, K, K, True) & KeepStoreVetrinaInterna.AllowedPriceList(1, 1, K, Nothing, True), "00150")
        E("vetrina senza la scelta: come sempre", KeepStoreVetrinaInterna.AllowedPriceList(0, 1, Nothing, K) & "" & KeepStoreVetrinaInterna.AllowedPriceList(1, 1, Nothing, Nothing) & KeepStoreVetrinaInterna.AllowedPriceList(5, 1, Nothing, K) & KeepStoreVetrinaInterna.AllowedPriceList(5, 1, K, K), "1105")
    End Sub
End Module
'@
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-hiddenprices-' + [Guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory -Path $work)
$reader = Read-Repo 'App_Code\KeepStorePriceVisibility.vb'; $shop = Read-Repo 'App_Code\KeepStoreVetrinaInterna.vb'
function Get-Bad([string]$a, [string]$b, [string]$name) {
    $d = Join-Path $work $name; [void](New-Item -ItemType Directory -Path $d)
    [IO.File]::WriteAllText((Join-Path $d 'a.vb'), $a); [IO.File]::WriteAllText((Join-Path $d 'b.vb'), $b); [IO.File]::WriteAllText((Join-Path $d 'h.vb'), $harness)
    Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter '*.dll' | Where-Object { $_.Name -match '^(MySql\.Data|System\.|BouncyCastle|Google\.Protobuf|K4os|ZstdSharp|Microsoft\.)' } | Copy-Item -Destination $d
    $exe = Join-Path $d 'h.exe'
    $out = & (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe') /nologo /optioninfer+ /target:exe /r:System.dll /r:System.Core.dll /r:System.Web.dll /r:System.Data.dll /r:System.Configuration.dll ('/r:' + (Join-Path $root 'Bin\MySql.Data.dll')) "/out:$exe" (Join-Path $d 'a.vb') (Join-Path $d 'b.vb') (Join-Path $d 'h.vb')
    if ($LASTEXITCODE -ne 0) { throw ('non compila: ' + (($out | Select-Object -Last 4) -join ' ')) }
    $lines = @(& $exe)
    if ($name -eq 'vera') { foreach ($l in $lines) { Note ($l.StartsWith('ok|')) ('A ' + $l.Substring(3)) }; Note ($lines.Count -eq 15) 'A tutti i 15 casi eseguiti' }
    return ,@($lines | Where-Object { -not $_.StartsWith('ok|') })
}
try {
    [void](Get-Bad $reader $shop 'vera')
    if (-not $SkipMutants -and $fails.Count -eq 0) {
        $n = 0
        foreach ($m in @(
            @('azienda non risolta = visibile', 'If companyId <= 0 Then Return If(snapshot.Hidden.Count > 0, DefaultText, Nothing)', ''),
            @('guasto senza lettura buona = visibile', 'If snapshot Is Nothing OrElse snapshot.Hidden Is Nothing Then Return DefaultText', 'If snapshot Is Nothing OrElse snapshot.Hidden Is Nothing Then Return Nothing'),
            @('lettura buona dimenticata al primo guasto', 'nowUtc - previous.GoodUtc <= KeepLastGood', 'False'),
            @('colonna della scritta assente = visibile', 'values = reader(False)', 'Throw'),
            @('permesso mancante = prezzi nascosti per sempre', '(ex.Number = 1142 OrElse ex.Number = 1143)', 'False'),
            @('vetrina: listino pubblico senza chiave', 'If effective = publicPriceListId AndAlso Not keyRequired Then', 'If effective = publicPriceListId Then'))) {
            $n++; $text = $reader + $shop
            if (-not $text.Contains($m[1])) { Note $false ('A mutazione non applicabile: ' + $m[0]); continue }
            Note ((Get-Bad ($reader.Replace($m[1], $m[2])) ($shop.Replace($m[1], $m[2])) ('m' + $n)).Count -gt 0) ('A mutazione presa: ' + $m[0])
        }
    }
} catch { Note $false ('A errore: ' + $_.Exception.Message) }
finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }

if ($fails.Count -gt 0) { Write-Host ('HIDDEN_PRICES FAIL: ' + ($fails -join '; ')); exit 1 }
if ($SkipLab) { Write-Host 'HIDDEN_PRICES PASS (senza sito LAB)'; exit 0 }

# ---------------------------------------------------------------- (C)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -SiteRoot $SitePath)) { exit 1 }
$doc = Read-Repo 'docs\PANNELLO_SITO_DB_SCRIPTS.md'
$who = (Get-Scalar "SELECT CONCAT(DATABASE(), '|', SUBSTRING_INDEX(CURRENT_USER(), '@', 1)) AS ksval;").Split('|')
function Mig([string]$k) { return [regex]::Match($doc, '(?s)## 20261225_SITE_SALES_MODE_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = '$($who[0])';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = '$($who[1])';") }
function Out-Sql([string]$sql) { $o = ((@(Invoke-Sql $sql -Write) | ForEach-Object { [string]$_ }) -join "`n"); if ($o -match 'ERROR \d+') { throw ('SQL: ' + [regex]::Match($o, 'ERROR[^\n]*').Value) }; return $o }
function Columns { return (Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce';") }
function Rows0 { return (Get-Scalar "SELECT COALESCE(GROUP_CONCAT(CONCAT_WS('/', id, AziendeId, EcommerceAbilitato, DataCreazione, DataModifica) ORDER BY id), '') AS ksval FROM aziende_ecommerce;") }
function Restart-LabSite {
    (Get-Item -LiteralPath (Join-Path $SitePath 'web.config')).LastWriteTime = Get-Date
    for ($i = 0; $i -lt 40; $i++) { try { if ((Invoke-Http '/login.aspx' (New-Jar)).Status -eq 200) { return } } catch { }; Start-Sleep -Seconds 3 }
    throw 'il sito LAB non riparte'
}
function New-Jar { return (Join-Path $tmp ('j' + [Guid]::NewGuid().ToString('N') + '.txt')) }

# Importi in qualunque forma: 1.234,56 | prezzo in JSON, attributi, dati per i motori e pixel (1234.56, 1234). "0,00" del carrello vuoto non conta.
$moneyText = New-Object Text.RegularExpressions.Regex('(?<![\d,.])\d{1,3}(?:\.\d{3})*,\d{2}(?!\d)|(?<![\d,.])\d+,\d{2}(?!\d)|(?:\u20AC|&euro;|&#8364;|\bEUR)\s?\d')
$moneyData = New-Object Text.RegularExpressions.Regex('(?i)"(?:price|priceValue|lowPrice|highPrice|value|minPrice|maxPrice|budget[a-z]*)"\s*:\s*"?\d*[1-9]|data-ks-(?:price|old-price)=["''][^"'']*\d|data-ks-cart-[a-z-]*(?:net|gross|total)=["''][^"'']*[1-9]')
# Testi che contengono numeri con la virgola e non sono prezzi: stili, script comuni e misure tecniche nelle descrizioni degli articoli.
function Get-Leaks([string]$body, [string[]]$needles) {
    $found = New-Object Collections.Generic.List[string]
    $texts = New-Object Collections.Generic.List[string]; $texts.Add($body)
    foreach ($mm in [regex]::Matches($body, 'name="__VIEWSTATE[^"]*"[^>]*value="([^"]*)"')) {
        try { $bytes = [Convert]::FromBase64String([Net.WebUtility]::HtmlDecode($mm.Groups[1].Value)); $texts.Add([Text.Encoding]::UTF8.GetString($bytes)); $texts.Add([Text.Encoding]::Unicode.GetString($bytes)) } catch { }
    }
    foreach ($n in $needles) { foreach ($t in $texts) { if ($t.IndexOf($n, [StringComparison]::Ordinal) -ge 0) { $found.Add('noto ' + $n); break } } }
    $visible = [regex]::Replace($body, '(?is)<style\b.*?</style>|data-ks-description=(["'']).*?\1', ' ')
    foreach ($mm in $moneyText.Matches($visible)) { if ($mm.Value -ne '0,00') { $s = [Math]::Max(0, $mm.Index - 40); $found.Add((($visible.Substring($s, $mm.Index - $s) -replace '\s+', ' ') + '[' + $mm.Value + ']')) } }
    foreach ($mm in $moneyData.Matches($visible)) { $found.Add('dato ' + $mm.Value) }
    return @($found)
}

# Articoli noti del listino 1: in offerta, senza offerta. Gli importi (netto, ivato, offerta) in tutte le scritture possibili.
$offerId = 18144; $plainId = 22145; $feedId = 9391; $feedPw = 'KsHidden-1'
function Forms([decimal]$v) { $r = [Math]::Round($v, 2, [MidpointRounding]::AwayFromZero); $it = [Globalization.CultureInfo]::GetCultureInfo('it-IT'); $en = [Globalization.CultureInfo]::InvariantCulture; return @($r.ToString('N2', $it), $r.ToString('0.00', $it), $r.ToString('0.00', $en)) }
$scriptText = 'Registrati per vedere <b>il prezzo</b> & ordinare'
$chat = 'curl.exe'

function Invoke-Post([string]$path, [string]$jar, [string]$body, [string]$referer, [string[]]$extra = @()) {
    $f = Join-Path $tmp ('p' + [Guid]::NewGuid().ToString('N') + '.txt'); [IO.File]::WriteAllText($f, $body, $utf8)
    $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.txt'); $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt')
    $a = @('--noproxy', '*', '-s', '--max-time', '60', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-b', $jar, '-c', $jar, '-D', $hdr, '-o', $out, '-w', '%{http_code}|%{remote_ip}', '-H', ('Origin: ' + $base), '-H', ('Referer: ' + $base + $referer), '--data-binary', ('@' + $f)) + $extra + @($base + $path)
    $w = ((& $chat @a) -join '').Split('|'); if ($w[1] -ne '127.0.0.1') { throw 'NOT_LOOPBACK' }
    $h = [IO.File]::ReadAllText($hdr); $loc = ''; $mm = [regex]::Match($h, '(?im)^Location:\s*(\S+)'); if ($mm.Success) { $loc = $mm.Groups[1].Value }
    return [pscustomobject]@{ Status = [int]$w[0]; Location = $loc; Body = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) }
}
function Get-Token([string]$jar) { $p = Invoke-Http '/compare.aspx' $jar; return [Net.WebUtility]::HtmlDecode([regex]::Match($p.Body, 'data-ks-async-cart-token="([^"]+)"').Groups[1].Value) }
function Send-Add([string]$jar, [int]$id) { return (Invoke-Post '/catalog_cart_async.aspx' $jar ('id=' + $id + '&tcid=-1&qty=1&requestId=' + [Guid]::NewGuid().ToString('N') + '&csrfToken=' + [Uri]::EscapeDataString((Get-Token $jar))) '/articoli.aspx' @('-H', 'X-Requested-With: XMLHttpRequest')) }
function Send-NativeAdd([string]$jar, [int]$id) { return (Invoke-Post '/cart_add.aspx' $jar ('csrfToken=' + [Uri]::EscapeDataString((Get-Token $jar)) + '&ReturnUrl=' + [Uri]::EscapeDataString("/articolo.aspx?id=$id") + '&ksCartAction=' + [Uri]::EscapeDataString("id=$id&tcid=-1&qty=1&requestId=" + [Guid]::NewGuid().ToString('N') + '&operation=cart-add')) "/articolo.aspx?id=$id") }
function Send-Compare([string]$jar) { $t = Get-Token $jar; return (Invoke-Post '/compare-commercial-snapshot.ashx' $jar ('{"products":[{"id":' + $offerId + ',"TCId":-1},{"id":' + $plainId + ',"TCId":-1}]}') '/compare.aspx' @('-H', 'X-Requested-With: XMLHttpRequest', '-H', 'Content-Type: application/json', '-H', ('X-KeepStore-CSRF: ' + $t))) }

$guide = '/search_suggest.aspx?mode=guided&limit=3&q=notebook&disponibile=1'
$extraUrls = @('/default.aspx', "/articolo.aspx?id=$offerId", "/articolo.aspx?id=$plainId", '/articoli.aspx?q=notebook', '/articoli.aspx?inpromo=1', '/articoli.aspx?q=notebook&ordinamento=P_basso', '/articoli.aspx?q=notebook&pmin=100&pmax=900',
    '/search_suggest.aspx?q=notebook', '/search_suggest.aspx?q=notebook%20sotto%20900%20euro', "/search_suggest.aspx?q=&recent=$offerId,$plainId", $guide, '/search_suggest.aspx?mode=guided2&limit=3&q=notebook&criteria=%5B%5D&skipped=%5B%5D',
    '/vetrina_interna.aspx?n=1', '/listini.aspx?stampa=3', "/export.aspx?id=$feedId&pwd=$feedPw", "/export_csv.aspx?id=$feedId&pwd=$feedPw")
# Tutte le risposte lette con lo stesso visitatore. Restituisce indirizzo -> risposta.
function Read-All([string]$jar, [string]$token) {
    $r = [ordered]@{}
    foreach ($u in (@("/articolo.aspx?id=$offerId") + $extraUrls + @("/feed.aspx?c=$token", "/feed.aspx?c=$token&anteprima=1") + @($scanPages | ForEach-Object { '/' + $_ }))) { if (-not $r.Contains($u)) { $r[$u] = Invoke-Http $u $jar } }
    $r['POST confronto'] = Send-Compare $jar
    return $r
}
function Count-Leaks($all, [string[]]$needles) { $c = [ordered]@{}; foreach ($u in $all.Keys) { $l = @(Get-Leaks $all[$u].Body $needles); if ($l.Count -gt 0) { $c[$u] = $l } }; return $c }

$saved = @{}
$folder = Join-Path $SitePath 'Public\assets\images\export'; $newFolder = $false
$cols0 = ''; $rows0 = ''; $mine = $false; $cart0 = 0
$buyer = "(SELECT id FROM login WHERE UserName = '$testUser')"
try {
    if ((Get-Scalar 'SELECT @@server_uuid AS ksval;') -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10') { throw 'non e il LAB' }
    $cols0 = Columns; $rows0 = Rows0
    if (@('5', '6') -notcontains $cols0 -or $rows0 -notmatch '(^|,)\d+/1/1/') { throw 'aziende_ecommerce del LAB in uno stato non previsto' }
    $p = (Get-Scalar "SELECT GROUP_CONCAT(CONCAT_WS('/', CAST(Prezzo AS DECIMAL(12,4)), CAST(PrezzoIvato AS DECIMAL(12,4))) ORDER BY ArticoliId SEPARATOR '/') AS ksval FROM articoli_listini WHERE ArticoliId IN ($offerId, $plainId) AND NListino = 1;").Split('/')
    if ($p.Count -ne 4) { throw 'articoli di prova senza prezzo nel listino 1' }
    $needles = @($p | ForEach-Object { Forms ([decimal]::Parse($_, [Globalization.CultureInfo]::InvariantCulture)) } | Select-Object -Unique)
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM carrello WHERE LoginId = $buyer AND ArticoliId IN ($offerId, $plainId);") -ne '0') { throw 'il cliente di prova ha gia gli articoli nel carrello' }
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM ``export`` WHERE ID = $feedId;") -ne '0') { throw 'catalogo di prova gia presente' }
    $cart0 = [int](Get-Scalar 'SELECT COALESCE(MAX(id), 0) AS ksval FROM carrello;'); $mine = $true
    $null = Out-Sql ("INSERT INTO ``export`` (ID, Descrizione, ``Password``, FormatString, NListino, IvaTipo, Giacenza, SpeseSpedizione, GiorniSpedizione, Azienda, Tipo, IdVettore, NListino2, Tutto_in_minuscolo, Google, Amazon, NoVettoreSuGratis, Abilitato) VALUES ($feedId, 'KSHIDDENPRICES', '$feedPw', '#id#|#Prezzo#', 1, 2, -1, 5, 2, 'www.taikun.it', 'txt', 0, 0, 0, 0, 0, 0, 1);" +
        " INSERT INTO export_filtri (ExportId, MarcheId, SettoriId, CategorieId, TipologieId, GruppiId, SottogruppiId, ArticoliId) VALUES ($feedId, -1, -1, -1, -1, -1, -1, $offerId), ($feedId, -1, -1, -1, -1, -1, -1, $plainId); INSERT INTO export_opzioni (ExportId) VALUES ($feedId);")
    $feedToken = Get-Scalar "SELECT TokenAccesso AS ksval FROM export_opzioni WHERE ExportId = $feedId;"

    # La cartella dei cataloghi del sito LAB: creata e resa scrivibile al sito come fa Test-ExportFeedEngine, tolta alla fine se prima non c'era.
    if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Force -Path $folder; $newFolder = $true }
    $null = & icacls.exe $folder /grant 'IIS APPPOOL\KeepStoreRegOrderLabPool-20261025:(OI)(CI)M' 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'ICACLS_FAILED' }

    # 1. Opzione assente dal database: il sito di oggi. La ricerca deve trovare gli importi, altrimenti la prova non vale.
    Restart-LabSite
    $guest = New-Jar; $null = Invoke-Http '/default.aspx' $guest
    $add = Send-Add $guest $offerId
    Check ($add.Status -eq 200 -and $add.Body -match '"ok":true') ('C01 colonne assenti: il visitatore aggiunge al carrello (' + $add.Status + ')')
    for ($i = 0; $i -lt 20; $i++) { if ((Invoke-Http "/feed.aspx?c=$feedToken" $guest).Status -eq 200) { break }; Start-Sleep -Seconds 3 }
    if ($i -eq 20) { Write-Host ('  catalogo di prova non pronto: ' + (Get-Scalar "SELECT COALESCE(UltimoErrore, '') AS ksval FROM export_stato WHERE ExportId = $feedId;")) }
    $before = Read-All $guest $feedToken; $seen = Count-Leaks $before $needles
    foreach ($u in @('/default.aspx', "/articolo.aspx?id=$offerId", "/articolo.aspx?id=$plainId", '/articoli.aspx?q=notebook', '/articoli.aspx?inpromo=1', '/carrello.aspx', '/search_suggest.aspx?q=notebook', $guide, '/vetrina_interna.aspx?n=1', "/feed.aspx?c=$feedToken", '/cart_state_async.aspx', 'POST confronto')) {
        Check ($seen.Contains($u)) ('C02 opzione spenta: importi trovati in ' + $u + ' (' + $(if ($seen.Contains($u)) { $seen[$u].Count } else { 'nessuno, ' + $before[$u].Status }) + ')')
    }

    Check ($before["/export.aspx?id=$feedId&pwd=$feedPw"].Status -eq 410 -and $before["/export_csv.aspx?id=$feedId&pwd=$feedPw"].Status -eq 410) 'C02b vecchi link dei cataloghi: ritirati (410)'

    # 2. Opzione accesa: stesse risposte, stesso visitatore con il carrello pieno.
    if ((Out-Sql (Mig 'forward')) -notmatch 'PANNELLO_SITO_FORWARD_OK') { throw 'script del pannello non applicato' }
    $null = Out-Sql ("UPDATE aziende_ecommerce SET PrezziSoloDopoAccesso = 1, TestoPrezziNascosti = '" + $scriptText + "' WHERE AziendeId = 1;")
    Restart-LabSite
    $after = Read-All $guest $feedToken; $leaks = Count-Leaks $after $needles
    foreach ($u in $leaks.Keys) { Check $false ('C03 opzione accesa: importi in ' + $u + ' (' + $leaks[$u].Count + '): ' + (($leaks[$u] | Select-Object -First 3) -join ' ; ')) }
    Check ($leaks.Count -eq 0) ('C03 opzione accesa: nessun importo in ' + $after.Count + ' risposte')
    $broken = @($after.Keys | Where-Object { $after[$_].Status -ge 500 -and $before[$_].Status -lt 500 })
    Check ($broken.Count -eq 0) ('C04 nessuna pagina in errore ' + ($broken -join ' '))
    $enc = [Net.WebUtility]::HtmlEncode($scriptText)
    foreach ($u in @('/default.aspx', "/articolo.aspx?id=$offerId", '/articoli.aspx?q=notebook')) {
        Check ($after[$u].Body.Contains($enc) -and -not $after[$u].Body.Contains($scriptText)) ('C05 la scritta scelta, codificata, in ' + $u)
        # resta il solo pulsante vuoto e nascosto dell'anteprima rapida, che lo script trasforma in accesso
        $buy = @([regex]::Matches($after[$u].Body, '<button[^>]*name=["'']ksCartAction["''][^>]*>') | Where-Object { $_.Value -notmatch 'id="ksQuickViewCartLink"' -or $_.Value -notmatch 'value=""' })
        Check ($buy.Count -eq 0 -and $after[$u].Body -match 'login\.aspx\?ReturnUrl=') ('C06 niente Acquista, invito ad accedere in ' + $u)
    }
    Check ($after["/articolo.aspx?id=$offerId"].Body -match ('login\.aspx\?ReturnUrl=%2farticolo\.aspx%3fid%3d' + $offerId)) 'C07 dalla scheda si torna allo stesso articolo'
    Check ($after["/articolo.aspx?id=$offerId"].Body -match '"@type":"Product"' -and $after["/articolo.aspx?id=$offerId"].Body -notmatch '"offers"') 'C08 dati per i motori: articolo senza offerta'
    $list = { param($x) (([regex]::Matches($x, 'articolo\.aspx\?id=(\d+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique) -join ',') }
    $pf = $after['/articoli.aspx?q=notebook&pmin=100&pmax=900']
    if ($pf.Status -eq 302 -and $pf.Location -notmatch 'pmin|pmax') { $pf = Invoke-Http ([Net.WebUtility]::HtmlDecode($pf.Location) -replace '^https://[^/]+', '') $guest }
    Check ((& $list $pf.Body) -ne '' -and (& $list $pf.Body) -eq (& $list $after['/articoli.aspx?q=notebook'].Body) -and (& $list $after['/articoli.aspx?q=notebook&ordinamento=P_basso'].Body) -eq (& $list $after['/articoli.aspx?q=notebook'].Body)) 'C09 filtro e ordine per prezzo scritti nell''indirizzo: ignorati'
    Check ($after['/articoli.aspx?q=notebook'].Body -notmatch 'P_basso|P_alto|txtCatalogPriceMin') 'C10 filtro e ordini per prezzo non proposti'
    $sb = $after['/search_suggest.aspx?q=notebook']
    Check ($sb.Status -eq 200 -and [regex]::Matches($sb.Body, '"priceReserved":true').Count -gt 0 -and $sb.Body -notmatch '"priceReserved":false') 'C11 la ricerca risponde ancora con gli articoli, tutti a prezzo riservato'
    Check ($after[$guide].Status -eq 403 -and $after['/search_suggest.aspx?mode=guided2&limit=3&q=notebook&criteria=%5B%5D&skipped=%5B%5D'].Status -eq 403) 'C11b guida acquisti: riservata'
    Check ($after['/cart_state_async.aspx'].Status -eq 200 -and $after['/cart_state_async.aspx'].Body -match '"count":0' -and $after['/cart_state_async.aspx'].Body -match 'Accedi') 'C11c carrello laterale: vuoto e valido'
    Check ($after['/vetrina_interna.aspx?n=1'].Status -eq 404) ('C11d vetrina interna senza chiave: chiusa (' + $after['/vetrina_interna.aspx?n=1'].Status + ')')
    Check ($after["/feed.aspx?c=$feedToken"].Status -eq 404 -and $after["/export.aspx?id=$feedId&pwd=$feedPw"].Status -eq 410 -and $after["/export_csv.aspx?id=$feedId&pwd=$feedPw"].Status -eq 410) 'C12 cataloghi fermi'
    Check ($after['/carrello.aspx'].Status -eq 302 -and $after['/carrello.aspx'].Location -match 'login\.aspx\?ReturnUrl=%2fcarrello') 'C13 carrello del visitatore: accesso'
    Check ($after['POST confronto'].Status -eq 200) ('C14 confronto: risponde senza prezzi (' + $after['POST confronto'].Status + ')')
    $rows = { Get-Scalar "SELECT CONCAT(COUNT(*), '/', COALESCE(SUM(Qnt), 0)) AS ksval FROM carrello WHERE ArticoliId IN ($offerId, $plainId);" }
    $r0 = & $rows
    $x = Send-Add $guest $plainId; $y = Send-NativeAdd $guest $plainId
    Check ($x.Status -eq 403 -and $x.Body -match 'Accedi' -and @(Get-Leaks $x.Body $needles).Count -eq 0) ('C15 aggiunta dal catalogo rifiutata (' + $x.Status + ')')
    Check ($y.Status -eq 303 -and $y.Location -match ('login\.aspx\?ReturnUrl=%2farticolo\.aspx%3fid%3d' + $plainId)) ('C16 aggiunta senza script: accesso con ritorno (' + $y.Status + ' ' + $y.Location + ')')
    Check ((& $rows) -eq $r0) ('C17 carrello nel database invariato (' + $r0 + ')')

    # L'altra azienda dello stesso database non ha fatto la scelta: i suoi visitatori vedono i prezzi e i suoi cataloghi escono.
    $other = & $chat @('--noproxy', '*', '-s', '-k', '--max-time', '120', '--resolve', 'www.webaffare.it:18843:127.0.0.1', "https://www.webaffare.it:18843/articolo.aspx?id=$offerId") | Out-String
    Check ($other -match 'ks-price-state--(sale|normal)' -and -not $other.Contains($enc)) 'C18 altra azienda dello stesso database: prezzi visibili come sempre'

    # Mutazioni sul sito, tutte insieme: ognuna sta in un file suo e deve far uscire il prezzo dal suo punto.
    if (-not $SkipMutants) {
        $muts = @(
            @('App_Code\CartStorefrontOwnerContext.vb', 'If KeepStorePriceVisibility.HiddenForCompany(tenant.CompanyId) Then Return Nothing', ''),
            @('App_Code\KeepStoreFeedService.vb', 'If KeepStorePriceVisibility.HiddenForCompany(cfg.CompanyId) Then', 'If False Then'),
            @('articoli.aspx.vb', 'If CatalogPricesReserved Then Return String.Empty', ''),
            @('search_suggest.aspx.vb', '                item.PriceValue = 0D', ''),
            @('vetrina_interna.aspx.vb', 'Dim keyRequired As Boolean = KeepStorePriceVisibility.HiddenForCompany(tenant.CompanyId)', 'Dim keyRequired As Boolean = False'),
            @('articolo.aspx.vb', 'Dim priceReserved As Boolean = KeepStorePriceVisibility.HiddenForCompany(tenant.CompanyId)', 'Dim priceReserved As Boolean = False'))
        foreach ($m in $muts) {
            $path = Join-Path $SitePath $m[0]; $bytes = [IO.File]::ReadAllBytes($path); $text = [IO.File]::ReadAllText($path, $utf8)
            if (-not $text.Contains($m[1])) { throw ('mutazione non applicabile in ' + $m[0]) }
            $saved[$path] = $bytes; [IO.File]::WriteAllText($path, $text.Replace($m[1], $m[2]), (New-Object Text.UTF8Encoding($true)))
        }
        Restart-LabSite
        $q = '/articoli.aspx?q=notebook'
        Check ((Invoke-Http '/default.aspx' $guest).Body -match 'ks-mini-cart-item') 'C19 mutazione presa: carrello del visitatore riaperto'
        for ($i = 0; $i -lt 20; $i++) { $fd = Invoke-Http "/feed.aspx?c=$feedToken" $guest; if ($fd.Status -ne 503) { break }; Start-Sleep -Seconds 3 }
        Check ($fd.Status -eq 200) 'C19 mutazione presa: catalogo consegnato'
        Check ((& $list (Invoke-Http ($q + '&pmin=100&pmax=900') $guest).Body) -ne (& $list (Invoke-Http $q $guest).Body)) 'C19 mutazione presa: filtro per prezzo ascoltato'
        Check (@(Get-Leaks (Invoke-Http '/search_suggest.aspx?q=notebook' $guest).Body $needles).Count -gt 0) 'C19 mutazione presa: prezzo nei dati della ricerca'
        Check (@(Get-Leaks (Invoke-Http '/vetrina_interna.aspx?n=1' $guest).Body $needles).Count -gt 0) 'C19 mutazione presa: vetrina interna senza chiave'
        Check ((Invoke-Http "/articolo.aspx?id=$offerId" $guest).Body -match '"offers"') 'C19 mutazione presa: prezzo nei dati per i motori'
        foreach ($k in @($saved.Keys)) { [IO.File]::WriteAllBytes($k, $saved[$k]); $saved.Remove($k) }
        Restart-LabSite
    }

    # 3. Lo stesso visitatore accede: prezzi e carrello ritrovati.
    $in = Invoke-Login $guest $false
    Check ($in.Status -eq 302) 'C20 accesso riuscito'
    foreach ($u in @("/articolo.aspx?id=$offerId", '/articoli.aspx?q=notebook', '/default.aspx', '/carrello.aspx', '/search_suggest.aspx?q=notebook')) { $b2 = Invoke-Http $u $guest; Check ($b2.Status -eq 200 -and @(Get-Leaks $b2.Body $needles).Count -gt 0) ('C21 chi e entrato vede i prezzi in ' + $u) }
    Check ((Get-Scalar "SELECT COUNT(*) AS ksval FROM carrello WHERE LoginId = $buyer AND ArticoliId = $offerId;") -eq '1') 'C22 il carrello di prima e passato al cliente'
    $null = Invoke-Post '/logout.aspx' $guest ('csrfToken=' + [Uri]::EscapeDataString((Get-Token $guest))) '/default.aspx'
    $out = Invoke-Http "/articolo.aspx?id=$offerId" $guest
    Check (@(Get-Leaks $out.Body $needles).Count -eq 0) 'C23 dopo l''uscita i prezzi spariscono'

    # 4. Opzione spenta: come prima.
    $null = Out-Sql 'UPDATE aziende_ecommerce SET PrezziSoloDopoAccesso = 0 WHERE AziendeId = 1;'
    Restart-LabSite
    $jar = New-Jar
    for ($i = 0; $i -lt 20; $i++) { if ((Invoke-Http "/feed.aspx?c=$feedToken" $jar).Status -eq 200) { break }; Start-Sleep -Seconds 3 }
    foreach ($u in @("/articolo.aspx?id=$offerId", '/articoli.aspx?q=notebook', "/feed.aspx?c=$feedToken")) { $b3 = Invoke-Http $u $jar; Check ($b3.Status -eq 200 -and @(Get-Leaks $b3.Body $needles).Count -gt 0) ('C30 opzione spenta di nuovo: prezzi in ' + $u) }
} catch { Write-Host ('  FAIL eccezione: ' + $_.Exception.Message + ' riga ' + $_.InvocationInfo.ScriptLineNumber); $e2e.Add('eccezione') }
finally {
    try {
        foreach ($k in @($saved.Keys)) { [IO.File]::WriteAllBytes($k, $saved[$k]) }
        if ($mine) {
            $null = Out-Sql "DELETE FROM carrello WHERE id > $cart0 AND ArticoliId IN ($offerId, $plainId);"
            $null = Out-Sql "DELETE FROM export_filtri WHERE ExportId = $feedId; DELETE FROM export_colonne WHERE ExportId = $feedId; DELETE FROM export_stato WHERE ExportId = $feedId; DELETE FROM export_opzioni WHERE ExportId = $feedId; DELETE FROM ``export`` WHERE ID = $feedId AND Descrizione = 'KSHIDDENPRICES';"
        }
        if ($cols0 -ne '' -and $cols0 -ne '12' -and (Columns) -eq '12') { $null = Out-Sql ("UPDATE aziende_ecommerce SET PrezziSoloDopoAccesso = 0, TestoPrezziNascosti = NULL WHERE AziendeId = 1; SET @KeepStoreConfirmPannelloRollback = 1;`n" + (Mig 'rollback')) }
        if ($cols0 -eq '5' -and (Columns) -eq '6') { $null = Out-Sql 'ALTER TABLE aziende_ecommerce DROP COLUMN ColoreAccento;' }
        if ($rows0 -ne '') { $d = [regex]::Match($rows0, '(?:^|,)\d+/1/1/[^/]*/([^,]*)').Groups[1].Value; $null = Out-Sql "UPDATE aziende_ecommerce SET DataModifica = '$d' WHERE AziendeId = 1;" }
        Check ((Columns) -eq $cols0 -and (Rows0) -eq $rows0) 'C99 tabella delle impostazioni come prima'
        Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match ('^[0-9A-Fa-f]{8}-' + $feedId + '-') } | Remove-Item -Force -ErrorAction SilentlyContinue
        if ($newFolder -and @(Get-ChildItem -LiteralPath $folder -File | Where-Object { $_.Name -ne 'web.config' }).Count -eq 0) { Remove-Item -LiteralPath $folder -Recurse -Force }
        Restart-LabSite
    } catch { Write-Host ('  FAIL ripristino: ' + $_.Exception.Message); $e2e.Add('ripristino') }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('HIDDEN_PRICES FAIL: ' + $e2e.Count + ' controlli'); exit 1 }
Write-Host 'HIDDEN_PRICES PASS'
