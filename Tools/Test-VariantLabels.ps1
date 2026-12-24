[CmdletBinding()]
param([switch]$Mutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# TAGLIE-COLORI-SITO-1B. Taglia e colore si leggono nel mini carrello, nel riepilogo del checkout e nell'e-mail d'ordine; un articolo
# senza varianti, una variante cancellata o di un altro articolo non scrivono nulla. L'e-mail si compone con una pagina di prova nel
# sito LAB (tolta alla fine) su un ordine esistente di PROVA, con le righe cambiate dentro una transazione annullata: nessun invio,
# nessun documento creato. Articoli di prova: KeepStoreLabVariantFixture.ps1. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$script:fail = 0; $script:checks = 0; $script:quiet = $false; $script:failed = @()
function Assert-That([string]$id, [bool]$ok, [string]$text) { if ($script:quiet) { if (-not $ok) { $script:failed += $id }; return }; $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabVariantFixture.ps1')

$probeName = 'ks_variant_label_probe.aspx'
$probePath = Join-Path $SitePath $probeName
$probe = @'
<%@ Page Language="VB" %>
<%@ Import Namespace="MySql.Data.MySqlClient" %>
<script runat="server">
Protected Sub Page_Load(sender As Object, e As EventArgs)
    If Not Request.IsLocal Then Response.StatusCode = 404 : Response.End()
    If Request.QueryString("r") <> "" Then
        Dim owner As New OrderStorefrontIdentity With {.DatabaseScopeKey = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), .CompanyId = 1, .LoginId = 2154, .UtentiId = 5630, .PriceListId = 1}
        Response.Write("TOKEN>>" & Server.UrlEncode(OrderConfirmationTokenService.CreateToken(Request.QueryString("r"), owner)) & "<<TOKEN")
        Return
    End If
    Dim docId As Integer = CInt(Request.QueryString("d"))
    Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
        conn.Open()
        Run(conn, "START TRANSACTION")
        Try
            Run(conn, "UPDATE documentirighe SET ArticoliId=" & CInt(Request.QueryString("a")) & ", TCid=" & CInt(Request.QueryString("t")) & ", Descrizione1='RIGA PROVATAGLIE' WHERE DocumentiId=" & docId)
            Dim identity As New OrderStorefrontIdentity With {.DatabaseScopeKey = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), .CompanyId = 1, .LoginId = 2154, .UtentiId = 5630}
            Dim inputs As New OrderConfirmationEmailInputs With {.IvaTipo = 2, .FromDocument = True, .NoteText = "", .LegacyNoteHtml = ""}
            Dim phase As String = "", code As String = ""
            Dim mail As TenantEmailDeliveryRequest = OrderConfirmationEmail.Build(conn, docId, "Ordine", 1, String.Empty, identity, inputs, phase, code)
            Response.Write("HTML>>" & mail.HtmlBody & "<<HTML TEXT>>" & Server.HtmlEncode(mail.PlainTextBody) & "<<TEXT")
        Finally
            Run(conn, "ROLLBACK")
        End Try
    End Using
End Sub
Private Sub Run(conn As MySqlConnection, sql As String)
    Using cmd As New MySqlCommand(sql, conn)
        cmd.ExecuteNonQuery()
    End Using
End Sub
</script>
'@

function Get-Mail([int]$doc, [int]$article, [int]$tc) {
    $r = Invoke-Http ('/' + $probeName + '?d=' + $doc + '&a=' + $article + '&t=' + $tc) (Join-Path $tmp 'probe.txt')
    if ($r.Status -ne 200 -or -not $r.Body.Contains('RIGA PROVATAGLIE')) { throw ('PROBE ' + $r.Status + ' ' + ([regex]::Match($r.Body, '(?s)<title>(.*?)</title>').Groups[1].Value)) }
    return [Net.WebUtility]::HtmlDecode($r.Body)
}

# Pagina di conferma di un ordine di prova gia completato, aperta dal suo cliente.
function Get-Receipt([string]$jar, $order) {
    $t = [regex]::Match((Invoke-Http ('/' + $probeName + '?r=' + $order[0]) (Join-Path $tmp 'probe.txt')).Body, 'TOKEN>>(.*?)<<TOKEN').Groups[1].Value
    $r = Invoke-Http ('/ordine.aspx?c=' + $t) $jar
    if ($r.Status -ne 200 -or -not $r.Body.Contains('ks-order-product')) { throw ('CONFERMA ' + $r.Status + ' ' + $r.Location) }
    return [Net.WebUtility]::HtmlDecode($r.Body)
}
function Get-Detail([string]$jar, $order) {
    $r = Invoke-Http ('/documentidettaglio.aspx?id=' + $order[1]) $jar
    if ($r.Status -ne 200) { throw ('DETTAGLIO ' + $r.Status + ' ' + $r.Location) }
    return [Net.WebUtility]::HtmlDecode($r.Body)
}

function Invoke-Scenario($m, [int]$doc, [int]$rowCount) {
    $label = 'Taglia L, colore Rosso'
    $mail = Get-Mail $doc $m['A'] $m['A2']
    $html = [regex]::Match($mail, '(?s)HTML>>(.*)<<HTML').Groups[1].Value; $text = [regex]::Match($mail, '(?s)TEXT>>(.*)<<TEXT').Groups[1].Value
    Assert-That 'L1' (([regex]::Matches($html, [regex]::Escape($label))).Count -eq $rowCount) 'e-mail: taglia e colore su ogni riga'
    Assert-That 'L2' ($text.Contains('Variante: ' + $label)) 'e-mail solo testo: taglia e colore'
    Assert-That 'L3' (-not (Get-Mail $doc $m['C'] -1).Contains('Variante')) 'e-mail: articolo senza varianti come prima'
    Assert-That 'L4' (-not (Get-Mail $doc $m['A'] $m['D1']).Contains('Variante') -and -not (Get-Mail $doc $m['A'] 2000000).Contains('Variante')) 'e-mail: variante di un altro articolo o cancellata non scrive nulla'

    $jar = Join-Path $tmp ('jl' + [Guid]::NewGuid().ToString('N') + '.txt')
    $null = Invoke-Login $jar $false
    $null = Invoke-Sql ('DELETE FROM carrello WHERE LoginId=2154 AND ArticoliId IN (' + $m['A'] + ',' + $m['C'] + ') AND ' + $LAB + ';') -Write
    foreach ($p in @(@($m['A'], $m['A2']), @($m['C'], -1))) {
        $page = (Invoke-Http ('/articolo.aspx?id=' + $p[0] + '&TCid=' + $p[1]) $jar).Body
        $tok = [Net.WebUtility]::HtmlDecode([regex]::Match($page, 'name="csrfToken"[^>]*value="([^"]*)"').Groups[1].Value)
        $f = Join-Path $tmp ('c' + [Guid]::NewGuid().ToString('N') + '.txt')
        [IO.File]::WriteAllText($f, ('csrfToken=' + [Uri]::EscapeDataString($tok) + '&operation=cart-add&id=' + $p[0] + '&tcid=' + $p[1] + '&qty=1&requestId=' + [Guid]::NewGuid().ToString('N')), $utf8)
        $o = & curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -b $jar -c $jar -o NUL -w '%{http_code}' -H ('Origin: ' + $base) -H ('Referer: ' + $base + '/articolo.aspx?id=' + $p[0]) -H 'Sec-Fetch-Mode: navigate' -H 'Sec-Fetch-Site: same-origin' --data ('@' + $f) ($base + '/cart_add.aspx')
        if ($o -ne '303') { throw ('CART_ADD ' + $o) }
    }
    $cart = [Net.WebUtility]::HtmlDecode((Invoke-Http '/carrello.aspx' $jar).Body)
    $mini = @([regex]::Matches($cart, '(?s)<article class="ks-mini-cart-item">.*?</article>') | ForEach-Object { $_.Value })
    $a = @($mini | Where-Object { $_.Contains('provataglie A') }); $c = @($mini | Where-Object { $_.Contains('provataglie C') })
    Assert-That 'L5' ($a.Count -eq 1 -and $a[0].Contains($label) -and $c.Count -eq 1 -and $c[0] -notmatch 'Taglia|Colore') 'mini carrello: taglia e colore solo dove ci sono'
    # il riepilogo sta nel secondo passo: si preme Continua (nessun ordine)
    $html1 = (Invoke-Http '/carrello.aspx' $jar).Body
    $set = @{}; $set[(Get-FieldName $html1 'btCompleta')] = 'Continua'
    $step = Invoke-Http '/carrello.aspx' $jar (New-FullFormFile $html1 $set) '/carrello.aspx'
    $order = [Net.WebUtility]::HtmlDecode($step.Body)
    $sum = [regex]::Match($order, '(?s)<div class="ks-sidebar-products">.*?</ul>').Value
    $items = @([regex]::Matches($sum, '(?s)<li class="item-product">.*?</li>') | ForEach-Object { $_.Value })
    if ($items.Count -gt 0) {
        $a = @($items | Where-Object { $_.Contains('provataglie A') }); $c = @($items | Where-Object { $_.Contains('provataglie C') })
        Assert-That 'L6' ($a.Count -eq 1 -and $a[0].Contains($label) -and $c.Count -eq 1 -and $c[0] -notmatch 'Taglia|Colore') 'riepilogo del checkout: taglia e colore solo dove ci sono'
        # Conferma e dettaglio: due ordini di prova con riga -1 e articoli diversi; una variante temporanea con id -1 appartiene solo
        # all'articolo del primo. Nessun documento viene toccato. Si toglie subito dopo. Il carrello si svuota prima: il mini carrello
        # sta in ogni pagina e scriverebbe la stessa etichetta.
        $null = Invoke-Sql ('DELETE FROM carrello WHERE LoginId=2154 AND ArticoliId IN (' + $m['A'] + ',' + $m['C'] + ') AND ' + $LAB + '; INSERT INTO articoli_tagliecolori (id,ArticoliId,TagliaId,ColoreId,Barcode) SELECT -1,' + $orders[0][2] + ',3,5,"KSTCS1AX" FROM DUAL WHERE ' + $LAB + ';') -Write
        try {
            $r1 = Get-Receipt $jar $orders[0]; $r2 = Get-Receipt $jar $orders[1]; $d1 = Get-Detail $jar $orders[0]; $d2 = Get-Detail $jar $orders[1]
        } finally { $null = Invoke-Sql ('DELETE FROM articoli_tagliecolori WHERE id=-1 AND Barcode="KSTCS1AX" AND ' + $LAB + ';') -Write }
        Assert-That 'L7' ($r1.Contains($label) -and -not $r2.Contains('colore Rosso')) 'conferma: taglia e colore solo sull articolo della variante'
        Assert-That 'L8' ($d1.Contains($label) -and -not $d2.Contains('colore Rosso')) 'dettaglio documento: taglia e colore solo sull articolo della variante'
    } else { Assert-That 'L6' $false ('riepilogo del checkout: non trovato nella pagina (stato ' + $step.Status + ')') }
}

$mutantTable = [ordered]@{
    AltroArticolo = @{ File = 'App_Code\OrderConfirmationEmail.vb'; Red = 'L4'; Old = 'atc.id = vr.TCId AND atc.ArticoliId = vr.ArticoliId'; New = 'atc.id = vr.TCId' }
    EmailSenza    = @{ File = 'App_Code\OrderConfirmationEmail.vb'; Red = 'L1 L2'; Old = 'product.VariantLabel = line.VariantLabel'; New = 'product.VariantLabel = String.Empty' }
    ConfermaAltro = @{ File = 'ordine.aspx.vb'; Red = 'L7'; Old = 'atc.id = vr.TCId AND atc.ArticoliId = vr.ArticoliId'; New = 'atc.id = vr.TCId' }
    TestoSenza    = @{ File = 'App_Code\KeepStoreEmailTemplate.vb'; Red = 'L2'; Old = 'AddPlainPart(parts, "Variante", product.VariantLabel)'; New = '' }
    MiniSenza     = @{ File = 'Public\ui\controls\MiniCart.ascx'; Red = 'L5'; Old = '<%# Server.HtmlEncode(KeepStoreVariantChoice.LabelFromData(Eval("taglia"), Eval("colore"))) %>'; New = '' }
}
$siteBytes = @{}; foreach ($mu in $mutantTable.Values) { $siteBytes[$mu.File] = [IO.File]::ReadAllBytes((Join-Path $SitePath $mu.File)) }
$null = Remove-VariantFixture
try {
    $map = New-VariantFixture
    $doc = (Get-Scalar 'SELECT CONCAT(d.id,"|",(SELECT COUNT(*) FROM vdocumentirighe r WHERE r.DocumentiId=d.id)) AS ksval FROM vdocumenticompleta d WHERE d.UtentiId=5630 AND d.AziendeId=1 AND EXISTS (SELECT 1 FROM documentirighe x WHERE x.DocumentiId=d.id) ORDER BY d.id DESC LIMIT 1;').Split('|')
    if ($doc.Count -ne 2) { throw 'NESSUN_ORDINE_DI_PROVA' }
    $orders = @((Get-Scalar 'SELECT GROUP_CONCAT(k ORDER BY u DESC SEPARATOR ";") AS ksval FROM (SELECT MAX(i.DocumentiId) u, SUBSTRING_INDEX(GROUP_CONCAT(CONCAT(i.RequestId,",",i.DocumentiId,",",r.ArticoliId) ORDER BY i.DocumentiId DESC),",",3) k FROM ordini_web_idempotenza i JOIN documenti d ON d.id=i.DocumentiId JOIN documentirighe r ON r.DocumentiId=d.id WHERE i.LoginId=2154 AND i.Stato="COMPLETED" AND d.AziendeId=1 AND d.UtentiId=5630 AND r.TCid=-1 AND r.ArticoliId>0 GROUP BY r.ArticoliId ORDER BY u DESC LIMIT 2) t;').Split(';') | ForEach-Object { , $_.Split(',') })
    if ($orders.Count -ne 2) { throw 'NESSUNA_COPPIA_DI_ORDINI_DI_PROVA' }
    [IO.File]::WriteAllText($probePath, $probe, $utf8)
    Invoke-Scenario $map ([int]$doc[0]) ([int]$doc[1])
    if ($Mutants) {
        foreach ($name in $mutantTable.Keys) {
            $mu = $mutantTable[$name]; $path = Join-Path $SitePath $mu.File; $src = $utf8.GetString($siteBytes[$mu.File])
            if (($src.Split([string[]]@($mu.Old), [StringSplitOptions]::None).Count - 1) -ne 1) { Write-Host ('MUTANTE NON APPLICABILE ' + $name); $script:fail++; continue }
            [IO.File]::WriteAllText($path, $src.Replace($mu.Old, $mu.New), $utf8)
            $script:quiet = $true; $script:failed = @()
            try { Invoke-Scenario $map ([int]$doc[0]) ([int]$doc[1]) } catch { $script:failed += ('ERRORE ' + $_.Exception.Message) }
            $script:quiet = $false
            [IO.File]::WriteAllBytes($path, $siteBytes[$mu.File])
            Assert-That ('M:' + $name) (($script:failed -join ' ') -eq $mu.Red) ('mutazione vista solo da ' + $mu.Red + ' (rossi: ' + ($script:failed -join ' ') + ')')
        }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); $script:fail++ } finally {
    foreach ($f in $siteBytes.Keys) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $siteBytes[$f]) }
    if (Test-Path -LiteralPath $probePath) { Remove-Item -LiteralPath $probePath -Force }
    Assert-That 'R0' ((Remove-VariantFixture) -and (Get-Scalar 'SELECT COUNT(*) AS ksval FROM documentirighe WHERE Descrizione1="RIGA PROVATAGLIE";') -eq '0') 'dati di prova tolti, TC a 0, nessuna riga di documento cambiata'
    Close-LabSite
}
Write-Host ('CHECKS=' + $script:checks + ' FAILURES=' + $script:fail)
if ($script:fail) { Write-Host 'VARIANT_LABELS_FAIL'; exit 1 }
Write-Host 'VARIANT_LABELS_PASS'
