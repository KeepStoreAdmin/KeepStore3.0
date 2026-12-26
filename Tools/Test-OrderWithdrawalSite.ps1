[CmdletBinding()]
param([string]$ShotDir = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# ORDER-WITHDRAWAL-ONLINE-1A. Recesso online nel browser, sul sito LAB (https, 127.0.0.1, porta 18843) con l'utente PROVA.
# Aggiunge al solo database LAB le tabelle di docs/RECESSO_DB_SCRIPTS.md, accende la funzione per l'azienda 1, prova i percorsi e alla fine
# cancella i recessi di prova e toglie tutto (rollback). Il profilo di posta del LAB resta spento durante la prova: nessuna e-mail vera.
# Se nel LAB mancano le colonne del Pannello del sito le aggiunge e alla fine le toglie. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles @() -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$doc = [IO.File]::ReadAllText((Join-Path $root 'docs\RECESSO_DB_SCRIPTS.md'), $utf8) -replace "`r`n", "`n"
function Script-Text([string]$k) {
    $s = [regex]::Match($doc, '(?s)## 20261226_ORDER_WITHDRAWAL_ONLINE_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value
    if (-not $s) { throw ('script assente ' + $k) }
    return $s.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = 'keepstore_regorder_lab_20261025';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = 'ks_claude_lab';")
}
$panelDoc = [IO.File]::ReadAllText((Join-Path $root 'docs\PANNELLO_SITO_DB_SCRIPTS.md'), $utf8) -replace "`r`n", "`n"
function Panel-Text([string]$k) {
    $s = [regex]::Match($panelDoc, '(?s)## 20261225_SITE_SALES_MODE_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value
    if (-not $s) { throw ('script del pannello assente ' + $k) }
    return $s.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = 'keepstore_regorder_lab_20261025';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = 'ks_claude_lab';")
}
function PanelColumns() { return Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce';" }
function Js($b, [string]$e) { return [string](Invoke-KsJs $b $e) }
function Text($b) { return (Js $b "(document.querySelector('.ks-withdrawal')||document.body).innerText") -replace '\s+', ' ' }
function Go($b, [string]$path) { Open-KsUrl $b ($base + $path) 300 | Out-Null; Start-Sleep -Milliseconds 400 }
function Press($b, [string]$sel) { Invoke-KsClick $b $sel; Start-Sleep -Milliseconds 700; for ($i = 0; $i -lt 100; $i++) { if ((Js $b 'document.readyState') -eq 'complete') { break }; Start-Sleep -Milliseconds 200 } }
function Shot($b, [string]$n) { if ($ShotDir) { Save-KsScreenshot $b (Join-Path $ShotDir ($n + '.png')) -FullPage } }
function Overflow($b) { return (Js $b 'document.documentElement.scrollWidth - document.documentElement.clientWidth') }
$m = '#MainContent_'
# Il collegamento del piede si vede senza aprire nessun gruppo, si tocca bene e non e coperto da un gruppo chiuso.
function FooterLink($b) { return (Js $b "(function(){var a=document.querySelectorAll('footer a[href=\""recesso.aspx\""]');if(a.length!=1)return 'n'+a.length;var r=a[0].getBoundingClientRect();return (a[0].offsetParent&&r.width>40&&r.height>=43.5&&r.right<=document.documentElement.clientWidth&&!a[0].closest('.tf-collapse-content'))?'ok':'no '+r.width+'x'+r.height})()") }
# Conferma d'ordine composta davvero dal sito LAB sull'ordine di PROVA: nessun invio.
$probePath = Join-Path $SitePath 'ks_withdrawal_mail_probe.aspx'
$probe = @'
<%@ Page Language="VB" %>
<%@ Import Namespace="MySql.Data.MySqlClient" %>
<script runat="server">
Protected Sub Page_Load(sender As Object, e As EventArgs)
    If Not Request.IsLocal Then Response.StatusCode = 404 : Response.End()
    Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
        conn.Open()
        Dim identity As New OrderStorefrontIdentity With {.DatabaseScopeKey = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), .CompanyId = 1, .LoginId = 2154, .UtentiId = 5630}
        Dim inputs As New OrderConfirmationEmailInputs With {.IvaTipo = 2, .FromDocument = True, .NoteText = "", .LegacyNoteHtml = ""}
        Dim phase As String = "", code As String = ""
        Dim mail As TenantEmailDeliveryRequest = OrderConfirmationEmail.Build(conn, CInt(Request.QueryString("d")), Request.QueryString("t"), 1, String.Empty, identity, inputs, phase, code)
        Response.ContentType = "text/plain"
        Response.Write("PESO>>" & Encoding.UTF8.GetByteCount(mail.HtmlBody) & "<<PESO HTML>>" & mail.HtmlBody & "<<HTML TEXT>>" & mail.PlainTextBody & "<<TEXT")
    End Using
End Sub
</script>
'@
$templatePath = Join-Path $SitePath 'App_Code\KeepStoreEmailTemplate.vb'; $templateBytes = [IO.File]::ReadAllBytes($templatePath)
function Get-Mail([string]$type) {
    $r = Invoke-Http ('/ks_withdrawal_mail_probe.aspx?d=' + $order + '&t=' + $type) (Join-Path $tmp 'probe.txt')
    if ($r.Status -ne 200 -or -not $r.Body.Contains('<<TEXT')) { throw ('PROBE ' + $r.Status + ' ' + $r.Body.Substring(0, [Math]::Min(300, $r.Body.Length))) }
    return @([regex]::Match($r.Body, '(?s)HTML>>(.*)<<HTML').Groups[1].Value, [regex]::Match($r.Body, '(?s)TEXT>>(.*)<<TEXT').Groups[1].Value, [regex]::Match($r.Body, 'PESO>>(\d+)').Groups[1].Value)
}
$installed = $false; $panel = $false; $b = $null; $mailOff = ''
try {
    # posta del LAB spenta per la durata della prova: nessuna e-mail vera, e il caso "posta ferma" e certo
    $mail = Get-Scalar "SELECT COALESCE(GROUP_CONCAT(EmailTransportId), '') AS ksval FROM aziende_email_transport WHERE Enabled = 1;"
    if ($mail -match '^[0-9,]+$') { $null = Invoke-Sql "UPDATE aziende_email_transport SET Enabled = 0 WHERE EmailTransportId IN ($mail);" -Write; $mailOff = $mail }
    if ((Get-Scalar 'SELECT COUNT(*) AS ksval FROM aziende_email_transport WHERE Enabled = 1;') -ne '0') { throw 'POSTA_LAB_ACCESA: prova non eseguita' }
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'recessi%';") -ne '0') { throw 'tabelle recessi gia presenti nel LAB: non le tocco' }
    $order = Get-Scalar "SELECT MAX(d.id) AS ksval FROM documenti d JOIN vlogin v ON v.UtentiId = d.UtentiId WHERE v.UserName = '$testUser' AND d.AziendeId = 1 AND d.TipoDocumentiId = 4 AND (d.Ordine_Web = 1 OR d.OrigineOrdine = 'WEB');"
    $foreign = Get-Scalar "SELECT MAX(d.id) AS ksval FROM documenti d WHERE d.AziendeId = 1 AND d.TipoDocumentiId = 4 AND (d.Ordine_Web = 1 OR d.OrigineOrdine = 'WEB') AND d.UtentiId NOT IN (SELECT UtentiId FROM vlogin WHERE UserName = '$testUser');"
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    # spento: nessuna traccia, pagina con il solo contatto
    Go $b '/recesso.aspx'; $t = Text $b
    Check ($t -match 'scrivi al negozio' -and $t -notmatch 'Conferma recesso' -and (Js $b "!!document.querySelector('footer a[href^=recesso]')") -eq 'false') 'spento e database senza tabelle: solo il contatto, nessuna voce nel piede'
    Go $b '/condizioni-vendita.aspx'; Check ((Js $b "!!document.querySelector('#MainContent_phWithdrawal, .ks-withdrawal__heading')") -eq 'false') 'spento: condizioni come prima'
    [IO.File]::WriteAllText($probePath, $probe, $utf8)
    $off = Get-Mail 'Ordine'; Check ($off[0] -notmatch 'recesso' -and $off[1] -notmatch 'recesso') 'spento: e-mail d''ordine senza recesso'

    if ((PanelColumns) -eq '5') {
        $panel = $true
        $o = Invoke-Sql (Panel-Text 'forward') -Write
        if ((PanelColumns) -ne '12') { throw ('pannello LAB: ' + (($o | Select-Object -Last 3) -join ' ')) }
    }
    $o = Invoke-Sql ((Script-Text 'forward')) -Write
    if (($o -join "`n") -notmatch 'RECESSO_FORWARD_OK') { throw ('forward LAB: ' + (($o | Select-Object -Last 3) -join ' ')) }
    $installed = $true
    $o = Invoke-Sql ((Script-Text 'dati').Replace('SET @ks_azienda_id = 0;', 'SET @ks_azienda_id = 1;').Replace('SET @ks_attivo = 0;', 'SET @ks_attivo = 1;')) -Write
    if (($o -join "`n") -notmatch 'RECESSO_DATI_OK') { throw 'dati LAB' }
    # la scelta e tenuta in memoria per poco: si aspetta che si accenda anche il piede (circa 2 minuti)
    for ($i = 0; $i -lt 40; $i++) { Go $b '/recesso.aspx'; if ((Js $b "!!document.querySelector('footer a[href^=recesso]')") -eq 'true') { break }; Start-Sleep -Seconds 4 }
    $t = Text $b
    Check ($t -match 'Accedi e scegli' -and (Js $b "!!document.querySelector('footer a[href=\""recesso.aspx\""]')") -eq 'true') 'acceso: scelta fra accesso e modulo, voce nel piede'
    Shot $b '01-scelta'
    Go $b '/condizioni-vendita.aspx'; $t = (Js $b "document.querySelector('.tf-privacy').innerText"); Check ($t -match '14 giorni' -and $t -match 'a tuo carico' -and (Js $b "!!document.querySelector('.tf-privacy a[href=\""recesso.aspx\""]')") -eq 'true') 'condizioni: informazioni e pulsante'

    foreach ($w in 360, 390, 767, 1366) {
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = $w; height = 844; deviceScaleFactor = 1; mobile = ($w -lt 700) }; Start-Sleep -Milliseconds 400
        $f = FooterLink $b; Check ($f -eq 'ok') ('piede a ' + $w + ': sempre visibile e toccabile (' + $f + ')')
        if ($w -eq 390 -and $ShotDir) { $null = Js $b "document.querySelector('footer a[href^=recesso]').scrollIntoView({behavior:'instant',block:'center'});1"; Start-Sleep -Milliseconds 500; Save-KsScreenshot $b (Join-Path $ShotDir '10-piede.png') }
    }
    $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = 390; height = 844; deviceScaleFactor = 2; mobile = $true }

    # e-mail d'ordine
    $on = Get-Mail 'Ordine'; $url = 'recesso.aspx?ordine=' + $order
    Check ($on[0].Contains($url) -and $on[0].Contains('entro 14 giorni') -and $on[0].Contains('a tuo carico') -and $on[0].Contains('Modulo tipo di recesso')) 'e-mail: informazioni complete e collegamento all''ordine'
    Check ($on[1].Contains($url) -and $on[1].Contains('a tuo carico') -and $on[1].Contains('Modulo tipo di recesso')) 'e-mail solo testo: informazioni complete'
    Check ([int]$on[2] -lt 90000) ('peso dell''e-mail: ' + $on[2] + ' byte, prima ' + $off[2])
    $quote = Get-Mail 'Preventivo'; Check ($quote[0] -notmatch 'Modulo tipo' -and $quote[1] -notmatch 'Modulo tipo') 'preventivo: nessuna informazione di recesso'
    if ($ShotDir) { [IO.File]::WriteAllText((Join-Path $ShotDir 'email.html'), $on[0], $utf8) }
    $broken = $utf8.GetString($templateBytes); $mark = 'Public Shared Function Render(ByVal model As KeepStoreEmailMessageModel) As KeepStoreEmailRenderResult'
    if (-not $broken.Contains($mark)) { throw 'resa non trovata' }
    try {
        [IO.File]::WriteAllBytes($templatePath, $utf8.GetBytes($broken.Replace($mark, $mark + "`r`n        If model IsNot Nothing Then Throw New InvalidOperationException()")))
        $fall = Get-Mail 'Ordine'
    } finally { [IO.File]::WriteAllBytes($templatePath, $templateBytes) }
    Check ($fall[0] -match 'La ringraziamo per aver preferito' -and $fall[0].Contains('Modulo tipo di recesso') -and $fall[1].Contains('Modulo tipo di recesso') -and $fall[1].Contains($url)) 'resa dell''e-mail fallita: il ripiego conserva le informazioni'

    # senza accesso
    Go $b '/recesso.aspx'; Press $b ($m + 'btnOpenForm'); Press $b ($m + 'btnContinue')
    Check ((Text $b) -match 'Scrivi il numero') 'modulo vuoto: dice che cosa manca'
    Set-KsValue $b ($m + 'txtNumber') '999999'; Set-KsValue $b ($m + 'txtYear') '2026'; Set-KsValue $b ($m + 'txtProducts') "tutto l'ordine"; Set-KsValue $b ($m + 'txtName') 'Prova Recesso'; Set-KsValue $b ($m + 'txtEmail') 'prova@example.test'
    Check ((Js $b "[].map.call(document.querySelectorAll('${m}ddlReason option'),function(o){return o.text}).join('|')") -match '^Preferisco non dirlo\|Ho cambiato idea\|.*\|Difettoso o danneggiato\|.*\|Altro motivo$') 'motivi del negozio in ordine, piu Altro motivo'
    $null = Js $b "(function(){var s=document.querySelector('${m}ddlReason');[].forEach.call(s.options,function(o){if(o.text=='Difettoso o danneggiato')s.value=o.value});return 1})()"
    Shot $b '02-modulo-senza-accesso'
    Press $b ($m + 'btnContinue'); $t = Text $b
    Check ($t -match 'Controlla e conferma' -and $t -match 'ordine n\. 999999' -and $t -match 'Prova Recesso' -and $t -match 'Difettoso o danneggiato' -and (Get-Scalar 'SELECT COUNT(*) AS ksval FROM recessi;') -eq '0') 'passo 2: riepilogo, niente ancora salvato'
    Press $b ($m + 'btnBack'); Check ((Js $b "document.querySelector('${m}txtNumber').value") -eq '999999') 'torna indietro: i dati restano'
    Press $b ($m + 'btnContinue'); Press $b ($m + 'btnConfirm'); $t = Text $b
    Check ($t -match 'Abbiamo ricevuto il tuo recesso il \d\d/\d\d/2026 alle \d\d:\d\d:\d\d' -and $t -match 'R[A-Z0-9-]{6,}' -and (Js $b 'location.search') -eq '?fatto=1') 'ricevuta a schermo con data e ora'
    Check ($t -match 'Difettoso o danneggiato' -and $t -match 'hai segnalato un problema del prodotto' -and $t -notmatch 'rispedizione . a tuo carico') 'prodotto difettoso: non dice che paga il cliente'
    Check ((Get-Scalar "SELECT CONCAT(COUNT(*), '/', MAX(Origine), '/', MAX(RicevutaStato), '/', MAX(DocumentiId IS NULL)) AS ksval FROM recessi;") -eq '1/2/3/1') 'registrato una volta, da verificare, nessuna posta a un estraneo'
    Go $b '/recesso.aspx?fatto=1'; Check ((Get-Scalar 'SELECT COUNT(*) AS ksval FROM recessi;') -eq '1') 'ricaricare la ricevuta non invia di nuovo'

    # con accesso, dal dettaglio dell'ordine
    Go $b ('/recesso.aspx?ordine=' + $order); Invoke-KsClick $b ($m + 'lnkSignIn'); Start-Sleep -Seconds 1
    Set-KsValue $b ($m + 'tbUsername') $testUser; Set-KsValue $b ($m + 'tbPassword') (Get-Secret); Press $b ($m + 'btnLogin'); Start-Sleep -Seconds 2
    Check ((Js $b 'location.pathname + location.search') -match ('recesso\.aspx\?ordine=' + $order) -and (Text $b) -match 'Passo 1 di 2') 'dopo l''accesso torna al suo ordine'
    Go $b ('/documentidettaglio.aspx?id=' + $order); Check ((Js $b "(document.querySelector('.ks-withdrawal-card')||{}).innerText||''") -match 'Recedere dal contratto qui') 'dettaglio ordine: riquadro con il pulsante'
    $null = Js $b "(document.querySelector('.ks-withdrawal-card')||document.body).scrollIntoView({behavior:'instant',block:'center'});1"; Start-Sleep -Milliseconds 600; if ($ShotDir) { Save-KsScreenshot $b (Join-Path $ShotDir '03-dettaglio.png') }
    Go $b '/documenti.aspx'
    Check ((Js $b "[].filter.call(document.querySelectorAll('.ks-doc-card__withdraw'),function(a){return a.getAttribute('href')=='recesso.aspx?ordine=$order'&&a.offsetHeight>=44&&a.innerText.indexOf('Recedere dal contratto qui')==0}).length") -eq '1') 'elenco ordini: collegamento sulla scheda dell''ordine'
    $shown = @((Js $b "[].map.call(document.querySelectorAll('.ks-doc-card__withdraw'),function(a){return a.getAttribute('href').split('=')[1]}).join(',')") -split ',' | Where-Object { $_ -match '^\d+$' })
    $cards = [int](Js $b "document.querySelectorAll('.ks-doc-card').length")
    $web = [int](Get-Scalar ("SELECT COUNT(*) AS ksval FROM documenti d WHERE d.id IN (" + ($shown -join ',') + ") AND d.TipoDocumentiId = 4 AND d.AziendeId = 1 AND (d.Ordine_Web = 1 OR d.OrigineOrdine = 'WEB');"))
    Check ($shown.Count -gt 0 -and $web -eq $shown.Count -and (Overflow $b) -le 0) ('elenco ordini: ' + $shown.Count + ' collegamenti su ' + $cards + ' schede, tutti ordini del sito')
    if ($ShotDir) { $null = Js $b "document.querySelector('.ks-doc-card__withdraw').scrollIntoView({behavior:'instant',block:'center'});1"; Start-Sleep -Milliseconds 500; Save-KsScreenshot $b (Join-Path $ShotDir '11-elenco.png') }
    if ($foreign) { Go $b ('/recesso.aspx?ordine=' + $foreign); Check ((Text $b) -match 'Non troviamo questo ordine' -and (Js $b "!!document.querySelector('.ks-withdrawal__lines select')") -eq 'false') 'ordine di un altro cliente: niente dati' }
    Go $b ('/recesso.aspx?ordine=' + $order); Shot $b '04-prodotti'
    Press $b ($m + 'btnContinue'); Check ((Text $b) -match 'Scegli almeno un prodotto') 'nessun pezzo scelto: lo dice'
    Check ((Js $b "document.querySelector('${m}txtEmail').value.indexOf('@')>0") -eq 'true') 'nome ed e-mail gia compilati'
    $null = Js $b "(function(){var s=document.querySelector('.ks-withdrawal__lines select');s.selectedIndex=1;return 1})()"
    Press $b ($m + 'btnContinue'); Shot $b '05-conferma'; Check ((Js $b "!!document.querySelector('.ks-withdrawal__message')") -eq 'false') 'l''avviso del passo 1 non resta al passo 2'
    Check ((Overflow $b) -le 0 -and (Js $b "document.querySelector('${m}btnConfirm').value") -eq 'Conferma recesso') 'conferma: pulsante di legge, niente scorrimento laterale'
    Press $b ($m + 'btnConfirm'); $t = Text $b; Shot $b '06-ricevuta'
    Check ($t -match 'Recesso inviato' -and $t -match 'non .{1,3} ancora partita' -and $t -match 'a tuo carico' -and (Js $b "!!document.querySelector('${m}btnResend')") -eq 'true') 'ricevuta: valida anche se la posta e ferma, con il nuovo invio'
    Check ((Get-Scalar "SELECT CONCAT(COUNT(*), '/', MAX(r.DocumentiId), '/', MAX(r.RicevutaStato), '/', (SELECT COUNT(*) FROM recessi_righe)) AS ksval FROM recessi r WHERE r.Origine = 1;") -eq ('1/' + $order + '/2/1')) 'salvato sull''ordine giusto con la sua riga'
    Press $b ($m + 'btnResend'); Check ((Text $b) -match 'stampa la ricevuta') 'nuovo invio subito: spiega di aspettare'
    Go $b ('/documentidettaglio.aspx?id=' + $order); Check ((Js $b "(document.querySelector('.ks-withdrawal-card')||{}).innerText||''") -match 'Recesso del \d\d/\d\d/2026 Ricevuto') 'dettaglio ordine: recesso con lo stato'
    Press $b '.ks-withdrawal-card__list a'; Check ((Text $b) -match 'Abbiamo ricevuto il tuo recesso') 'dal dettaglio si riapre la ricevuta'

    # sessione persa mentre compila
    Go $b '/recesso.aspx'; Check ((Js $b "!!document.querySelector('.ks-withdrawal__orders a')") -eq 'true') 'elenco dei suoi ordini'; Shot $b '07-elenco'
    # un invio falsificato (cookie di protezione di un altro) non salva nulla
    $n = Get-Scalar 'SELECT COUNT(*) AS ksval FROM recessi;'
    Go $b '/recesso.aspx'; Press $b ($m + 'btnOpenForm'); Set-KsValue $b ($m + 'txtNumber') '5'; Set-KsValue $b ($m + 'txtYear') '2026'; Set-KsValue $b ($m + 'txtProducts') 'x'; Set-KsValue $b ($m + 'txtName') 'x'; Set-KsValue $b ($m + 'txtEmail') 'x@example.test'; Press $b ($m + 'btnContinue')
    # la pagina e legata al cookie di chi l'ha aperta: con un cookie diverso e come se l'invio venisse da un altro sito
    $null = Invoke-KsCdp $b 'Network.setCookie' @{ name = '__AntiXsrfToken'; value = [Guid]::NewGuid().ToString('N'); url = $base + '/'; path = '/'; secure = $true; httpOnly = $true }
    Press $b ($m + 'btnConfirm'); Check ((Text $b) -notmatch 'Recesso inviato' -and (Get-Scalar 'SELECT COUNT(*) AS ksval FROM recessi;') -eq $n) 'invio con protezione falsa: niente salvato'
    foreach ($w in 360, 1366) {
        $null = Invoke-KsCdp $b 'Emulation.setDeviceMetricsOverride' @{ width = $w; height = 900; deviceScaleFactor = 1; mobile = ($w -lt 700) }
        Go $b ('/recesso.aspx?fatto=1'); Shot $b ('08-ricevuta-' + $w); $ov = Overflow $b; Check ([int]$ov -le 0) ('larghezza ' + $w + ' (' + $ov + '): niente scorrimento laterale')
    }
} catch { $e2e.Add('errore'); Write-Host ('  FAIL ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); if ($b) { try { Write-Host (Text $b).Substring(0, 300) } catch { } } }
finally {
    if ($b) { Stop-KsBrowser $b }
    [IO.File]::Delete($probePath)
    if ($installed) {
        $o = Invoke-Sql ("DELETE FROM recessi_righe; DELETE FROM recessi;`nSET @KeepStoreConfirmRecessoRollback = 1;`n" + (Script-Text 'rollback')) -Write
        Check (($o -join "`n") -match 'RECESSO_ROLLBACK_OK') 'LAB rimesso com''era'
    }
    if ($panel) {
        $null = Invoke-Sql ("SET @KeepStoreConfirmPannelloRollback = 1;`n" + (Panel-Text 'rollback')) -Write
        if ((PanelColumns) -eq '6') { $null = Invoke-Sql 'ALTER TABLE aziende_ecommerce DROP COLUMN ColoreAccento;' -Write }
        Check ((PanelColumns) -eq '5') 'colonne del pannello tolte dal LAB'
    }
    if ($mailOff) {
        $null = Invoke-Sql "UPDATE aziende_email_transport SET Enabled = 1 WHERE EmailTransportId IN ($mailOff);" -Write
        Check ((Get-Scalar "SELECT GROUP_CONCAT(EmailTransportId) AS ksval FROM aziende_email_transport WHERE Enabled = 1;") -eq $mailOff) 'posta del LAB rimessa com''era'
    }
    Close-LabSite
}
if ($e2e.Count) { Write-Host ('RECESSO_SITO FAIL (' + $e2e.Count + ')'); exit 1 }
Write-Host 'RECESSO_SITO PASS'
exit 0
