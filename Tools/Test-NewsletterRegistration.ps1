[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipLab, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# NEWSLETTER-WEB-1B. Registrazione dal sito: casella "Voglio ricevere la newsletter" NON spuntata e non obbligatoria.
# Decisioni del PO: casella vuota = iscritto come oggi (utenti.NewsLetter = 1, consenso NON verificato); casella spuntata = iscrizione
# esplicita con consenso (routine NewsletterImposta del database, origine registrazione_web), anche se l'indirizzo era disiscritto.
# Se la routine manca (database non ancora allineato) o rifiuta, l'account si crea lo stesso. Tolta la finestra newsletter di Page.master
# che diceva "Iscrizione completata" senza registrare nulla.
# (A) controlli del sorgente, (B) mutazioni, (C) prova reale sul sito LAB (https, 127.0.0.1, porta 18843) con il database LAB:
# applica gli script della newsletter dal documento se mancano e li toglie alla fine; registra clienti sintetici (@example.test) e li cancella.
# Sulla sola copia LAB il servizio esterno delle citta (CityRegistry) e sostituito da un valore fisso: dal LAB non e raggiungibile.
# Mai password, cookie o dati personali in output. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
$files = @{
    page = Read-Repo 'registrazione.aspx'
    code = Read-Repo 'registrazione.aspx.vb'
    master = Read-Repo 'Page.master'
    catalog = Read-Repo 'App_Code\KeepStoreCookieCatalog.vb'
}

# ---------------------------------------------------------------- (A) sorgente
function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fail = New-Object Collections.Generic.List[string]
    $p = [string]$f.page; $c = [string]$f.code; $m = [string]$f.master; $k = [string]$f.catalog
    # S01 casella dentro il riquadro dei consensi, NON spuntata, senza validatore
    $box = [regex]::Match($p, '<asp:CheckBox\b[^>]*\bID="cbNewsletter"[^>]*/>')
    if (-not $box.Success) { $fail.Add('S01 casella cbNewsletter assente') }
    else {
        if ($box.Value -match '(?i)\bChecked="True"') { $fail.Add('S01 casella spuntata per default') }
        $panel = [regex]::Match($p, '(?s)<asp:Panel ID="PnlPrivacy".*?</asp:Panel>')
        if (-not $panel.Success -or $panel.Value.IndexOf('ID="cbNewsletter"', [StringComparison]::Ordinal) -lt 0) { $fail.Add('S01 casella fuori dal riquadro dei consensi') }
        if ($p -match 'ControlToValidate="cbNewsletter"') { $fail.Add('S01 casella resa obbligatoria') }
    }
    # S02 la casella vuota non cambia il flag del cliente (decisione del PO)
    if ($c -notmatch 'cmd\.Parameters\.AddWithValue\("\?parNewsLetter", "1"\)') { $fail.Add('S02 parNewsLetter non e piu 1') }
    # S03 la routine si chiama solo con la casella spuntata, con iscrizione 1, consenso 1, origine registrazione_web
    $call = [regex]::Match($c, '(?s)If Me\.cbNewsletter\.Checked Then\s+(.*?)End If')
    if (-not $call.Success) { $fail.Add('S03 chiamata non condizionata alla casella') }
    else {
        $b = $call.Groups[1].Value
        if ($b -notmatch 'RegisterNewsletterConsent\(') { $fail.Add('S03 la casella non registra il consenso') }
    }
    if ($c -notmatch '(?s)Private Sub RegisterNewsletterConsent\(.*?"NewsletterImposta".*?End Sub') { $fail.Add('S03 routine NewsletterImposta non chiamata') }
    else {
        $s = [regex]::Match($c, '(?s)Private Sub RegisterNewsletterConsent\(.*?End Sub').Value
        if ($s -notmatch '"\?parIscritto",\s*1\)' -or $s -notmatch '"\?parConsenso",\s*1\)' -or $s -notmatch '"\?parOrigine",\s*"registrazione_web"\)') { $fail.Add('S03 parametri della routine') }
        if ($s -notmatch '"\?parAziendeId",\s*companyId\)') { $fail.Add('S03 azienda non quella della registrazione') }
        if ($s -notmatch '(?s)Catch ex As Exception\s+KeepStoreLog\.') { $fail.Add('S04 errore della routine non tollerato o non registrato') }
        if ($s -match 'Throw') { $fail.Add('S04 errore della routine rilanciato') }
        if ($s -match 'KeepStoreLog\.[A-Za-z]+\([^\r\n]*email') { $fail.Add('S05 e-mail nel registro') }
        if ($s -match 'ex\.Message|ex\.ToString|KeepStoreLog\.Error') { $fail.Add('S05 eccezione nel registro') }
        if ($s -notmatch 'Using nl As New MySqlCommand\("NewsletterImposta", conn, tx\)' -or $s -match '\bcmd\.') { $fail.Add('S09 comando non locale') }
        if ($s -notmatch 'tx = conn\.BeginTransaction\(\)' -or $s -notmatch '(?s)If newsletterId > 0 Then\s+tx\.Commit\(\)\s+KeepStoreLog\.Info\([^\r\n]*"result=ok"\)\s+Else\s+tx\.Rollback\(\)' -or $s -notmatch '(?s)Catch ex As Exception.*?tx\.Rollback\(\)') { $fail.Add('S10 transazione della sola chiamata') }
    }
    # S06 ordine: dopo l'account creato, prima della e-mail di conferma
    $iAdd = $c.IndexOf('If Not AggiungiUtente(codice) Then', [StringComparison]::Ordinal)
    $iBox = $c.IndexOf('If Me.cbNewsletter.Checked Then', [StringComparison]::Ordinal)
    $iMail = $c.IndexOf('Email("Conferma registrazione al sito ", 1)', [StringComparison]::Ordinal)
    if ($iAdd -lt 0 -or $iBox -lt 0 -or $iMail -lt 0 -or -not ($iAdd -lt $iBox -and $iBox -lt $iMail)) { $fail.Add('S06 ordine account, consenso, e-mail') }
    # S07 finestra newsletter morta tolta da Page.master (markup, script, archivio di sessione)
    foreach ($needle in @('ksNewsletterModal', 'ks-newsletter-modal', 'ksNewsletterSubmit', 'ksNewsletterEmail', 'ks_newsletter_shown', 'Iscrizione completata')) {
        if ($m.IndexOf($needle, [StringComparison]::Ordinal) -ge 0) { $fail.Add('S07 Page.master contiene ancora ' + $needle) }
    }
    # S08 catalogo dei cookie senza la chiave tolta, showPopup resta (main.js)
    if ($k.IndexOf('ks_newsletter_shown', [StringComparison]::Ordinal) -ge 0) { $fail.Add('S08 catalogo con ks_newsletter_shown') }
    if ($k -notmatch 'Keys\("showPopup"\)') { $fail.Add('S08 catalogo senza showPopup') }
    if (-not $Quiet) { foreach ($x in $fail) { Write-Host ('  FAIL ' + $x) } }
    return ($fail.Count -eq 0)
}
$sourceFailed = $false
Write-Host '(A) sorgente'
if (-not (Test-Source $files)) { $sourceFailed = $true; Write-Host 'NEWSLETTER_REGISTRATION sorgente: FAIL' } else { Write-Host '  ok   sorgente' }

# ---------------------------------------------------------------- (B) mutazioni
if (-not $SkipMutants -and -not $sourceFailed) {
    $mutants = @(
        @{ Id = 'M01_BOX_CHECKED'; File = 'page'; Old = 'ID="cbNewsletter" runat="server"'; New = 'ID="cbNewsletter" Checked="True" runat="server"' },
        @{ Id = 'M02_FLAG_FROM_BOX'; File = 'code'; Old = 'cmd.Parameters.AddWithValue("?parNewsLetter", "1")'; New = 'cmd.Parameters.AddWithValue("?parNewsLetter", If(Me.cbNewsletter.Checked, "1", "0"))' },
        @{ Id = 'M03_CALL_ALWAYS'; File = 'code'; Old = 'If Me.cbNewsletter.Checked Then'; New = 'If True Then' },
        @{ Id = 'M04_NO_CONSENT'; File = 'code'; Old = '"?parConsenso", 1)'; New = '"?parConsenso", 0)' },
        @{ Id = 'M05_WRONG_ORIGIN'; File = 'code'; Old = '"?parOrigine", "registrazione_web")'; New = '"?parOrigine", "gestionale")' },
        @{ Id = 'M06_RETHROW'; File = 'code'; Old = 'KeepStoreLog.Info("registrazione-newsletter", "result=failed code=" & NewsletterFailureCode(ex))'; New = 'KeepStoreLog.Info("registrazione-newsletter", "result=failed code=" & NewsletterFailureCode(ex)) : Throw' },
        @{ Id = 'M10_SHARED_CMD'; File = 'code'; Old = 'Using nl As New MySqlCommand("NewsletterImposta", conn, tx)'; New = 'Using nl As MySqlCommand = cmd' },
        @{ Id = 'M11_NO_TRANSACTION'; File = 'code'; Old = 'tx = conn.BeginTransaction()'; New = 'tx = Nothing' },
        @{ Id = 'M12_LOG_EXCEPTION'; File = 'code'; Old = '"result=failed code=" & NewsletterFailureCode(ex))'; New = '"result=failed " & ex.Message)' },
        @{ Id = 'M13_COMMIT_ON_REJECT'; File = 'code'; Old = 'If newsletterId > 0 Then'; New = 'If newsletterId > -2 Then' },
        @{ Id = 'M07_MODAL_KEPT'; File = 'master'; Old = '</form>'; New = '<div id="ksNewsletterModal"></div></form>' },
        @{ Id = 'M08_CATALOG_KEY_KEPT'; File = 'catalog'; Old = 'Keys("showPopup")'; New = 'Keys("showPopup", "ks_newsletter_shown")' },
        @{ Id = 'M09_UNSUBSCRIBE'; File = 'code'; Old = '"?parIscritto", 1)'; New = '"?parIscritto", 0)' }
    )
    $survived = New-Object Collections.Generic.List[string]
    foreach ($mu in $mutants) {
        $text = [string]$files[$mu.File]
        $i = $text.IndexOf($mu.Old, [StringComparison]::Ordinal)
        if ($i -lt 0) { $survived.Add($mu.Id + ' (ancora non trovata)'); continue }
        $copy = $files.Clone()
        $copy[$mu.File] = $text.Substring(0, $i) + $mu.New + $text.Substring($i + $mu.Old.Length)
        if (Test-Source $copy -Quiet) { $survived.Add($mu.Id) }
    }
    if ($survived.Count -gt 0) { Write-Host ('NEWSLETTER_REGISTRATION FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti uccisi: ' + $mutants.Count)
}
if ($SkipLab) { if ($sourceFailed) { exit 1 }; Write-Host 'NEWSLETTER_REGISTRATION PASS (senza prova sul sito LAB)'; exit 0 }

# ---------------------------------------------------------------- (C) prova reale sul sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$doc = Read-Repo 'docs\NEWSLETTER_DB_SCRIPTS.md'
$mig = @{}
foreach ($k in @('forward', 'rollback')) {
    $mm = [regex]::Match($doc, '(?s)## 20261129_NEWSLETTER_TABLE_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if (-not $mm.Success) { throw ('script non trovato nel documento: ' + $k) }
    $mig[$k] = ($mm.Groups[1].Value -replace '\r\n', "`n")
}
function Sql-Out([string]$sql, [switch]$Write) { return ((@(Invoke-Sql $sql -Write:$Write) | ForEach-Object { [string]$_ }) -join "`n") }
function Sql-Failed([string]$o) { return ($o -match '(?m)^stderr:' -or $o -match 'ERROR \d+' -or $o -notmatch 'client exit=0') }
function Objects { return (Get-Scalar "SELECT CONCAT((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti'), '/', (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'Newsletter%'), '/', (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'NewsletterUtenti%')) AS ksval;") }
function Footprint { return (Get-Scalar "SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', Id, COALESCE(Email, ''), COALESCE(NewsLetter, -1)))), 0)) AS ksval FROM utenti WHERE COALESCE(Email, '') NOT LIKE 'ks.nlweb.%@example.t%';") }
function Remove-Synthetic {
    $sql = "DELETE l FROM login l INNER JOIN utenti u ON u.id = l.UtentiId WHERE u.Email LIKE 'ks.nlweb.%@example.t%';" +
           " DELETE i FROM utentiindirizzi i INNER JOIN utenti u ON u.id = i.UtenteId WHERE u.Email LIKE 'ks.nlweb.%@example.t%';" +
           " DELETE r FROM utentirapporto r INNER JOIN utenti u ON u.id = r.UtenteId WHERE u.Email LIKE 'ks.nlweb.%@example.t%';" +
           " DELETE FROM utenti WHERE Email LIKE 'ks.nlweb.%@example.t%';"
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti';") -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE 'ks.nlweb.%@example.t%';" }
    $null = Invoke-Sql $sql -Write
}
# Stato del cliente e della riga newsletter: NewsLetter|Iscritto/IscrittoDiretto/DisiscrittoEsplicito/ConsensoVerificato/DataConsenso/stessa azienda
function State([string]$mail) {
    return (Get-Scalar ("SELECT CONCAT_WS('|', (SELECT GROUP_CONCAT(u.NewsLetter) FROM utenti u WHERE u.Email = '" + $mail + "'), COALESCE((SELECT CONCAT_WS('/', n.Iscritto, n.IscrittoDiretto, n.DisiscrittoEsplicito, n.ConsensoVerificato, IF(n.DataConsenso IS NULL, 'N', 'S'), IF(n.AziendeId = (SELECT MAX(u.AziendeId) FROM utenti u WHERE u.Email = '" + $mail + "'), 'A', 'X')) FROM newsletter_iscritti n WHERE n.Email = '" + $mail + "'), 'nessuna')) AS ksval;"))
}
$logFile = Join-Path $SitePath 'App_Data\Logs\registrazione-newsletter.log'
function Log-Text { if (Test-Path -LiteralPath $logFile) { return [IO.File]::ReadAllText($logFile) } else { return '' } }
function Count-Users([string]$mail) { return (Get-Scalar ("SELECT COUNT(*) AS ksval FROM utenti WHERE Email = '" + $mail + "';")) }

# file del sito LAB: copia del candidato (registrazione.aspx.vb con il servizio delle citta sostituito), originali rimessi alla fine
$siteFiles = @('registrazione.aspx', 'registrazione.aspx.vb', 'Page.master', 'App_Code\KeepStoreCookieCatalog.vb')
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, $utf8) }
$stub = $files.code
$stub = $stub.Replace('cityRegistry.GetCitiesFromPostcodeCode(cap)', 'KsLabCityStub("name_city", "NAPOLI")').Replace('cityRegistry.GetProvinceFromCity(citta)', 'KsLabCityStub("abbreviation", "NA")')
$iEnd = $stub.LastIndexOf('End Class', [StringComparison]::Ordinal)
$stub = $stub.Substring(0, $iEnd) + "Private Shared Function KsLabCityStub(ByVal col As String, ByVal v As String) As DataSet`r`nDim ds As New DataSet()`r`nDim t As DataTable = ds.Tables.Add()`r`nt.Columns.Add(col)`r`nt.Rows.Add(v)`r`nReturn ds`r`nEnd Function`r`n" + $stub.Substring($iEnd)

$applied = $false
$fp0 = ''
function Register([string]$tag, [bool]$box, [string]$domain = 'example.test') {
    $jar = Join-Path $tmp ('r' + $tag + '.txt')
    $p = Invoke-Http '/registrazione.aspx' $jar
    if ($p.Status -ne 200) { return [pscustomobject]@{ Status = $p.Status; Location = 'GET'; Box = '' } }
    $boxTag = [regex]::Match($p.Body, '<input\b[^>]*name="[^"]*cbNewsletter"[^>]*>')
    $pre = 'ctl00$MainContent$'; $n = Get-FieldName $p.Body 'tbCap'; if ($n -ne '') { $pre = $n.Substring(0, $n.Length - 5) }
    # la casella si spunta PRIMA del postback intermedio del CAP: la pagina rigenerata deve riportarla spuntata (il POST finale la rilegge da li)
    $capSet = @{ '__EVENTTARGET' = ($pre + 'tbCap'); '__EVENTARGUMENT' = ''; ($pre + 'tbCap') = '80100' }
    if ($box) { $capSet[($pre + 'cbNewsletter')] = 'on' }
    $f = New-FullFormFile $p.Body $capSet
    $p2 = Invoke-Http '/registrazione.aspx' $jar $f '/registrazione.aspx'
    if ($p2.Status -ne 200) { return [pscustomobject]@{ Status = $p2.Status; Location = 'CAP ' + $p2.Location; Box = '' } }
    $kept = [regex]::Match($p2.Body, '<input\b[^>]*name="[^"]*cbNewsletter"[^>]*>').Value
    if ($box -ne ($kept -match '\bchecked\b')) { return [pscustomobject]@{ Status = 0; Location = 'casella non conservata dopo il CAP'; Box = $kept; Mail = '' } }
    $letters = 'BCDFGHLMNPRSTVZ'; $rnd = New-Object Random
    $cf = (-join (1..6 | ForEach-Object { $letters[$rnd.Next($letters.Length)] })) + '80A01F839' + $letters[$rnd.Next($letters.Length)]
    $mail = 'ks.nlweb.' + $tag + '@' + $domain
    $word = 'Kx' + [Guid]::NewGuid().ToString('N').Substring(0, 12)
    $set = @{ ($pre + 'btRegistrati') = 'REGISTRATI'; ($pre + 'tbNomeCognome') = 'KSNLWEB PROVA'; ($pre + 'tbRagioneSociale') = 'KSNLWEB PROVA'; ($pre + 'tbCodiceFiscale') = $cf; ($pre + 'tbIndirizzo') = 'VIA PROVA 1'
        ($pre + 'tbTelefono') = '0810000000'; ($pre + 'tbUsername') = ('ksnlweb' + $tag); ($pre + 'tbPassword') = $word; ($pre + 'tbPasswordConferma') = $word
        ($pre + 'tbEmail') = $mail; ($pre + 'tbEmailConferma') = $mail; ($pre + 'cbPrivacy') = 'on'; ($pre + 'cbCondizioniVendita') = 'on' }
    $f = New-FullFormFile $p2.Body $set
    $r = Invoke-Http '/registrazione.aspx' $jar $f '/registrazione.aspx'
    if ($env:KS_NL_DUMP -and $r.Status -ne 302) { [IO.File]::WriteAllText($env:KS_NL_DUMP, $r.Body, $utf8) }
    return [pscustomobject]@{ Status = $r.Status; Location = $r.Location; Box = $boxTag.Value; Mail = $mail }
}

try {
    $o0 = Objects
    Check ($o0 -eq '0/0/0') ('C00 LAB senza oggetti newsletter alla partenza (trovati ' + $o0 + ')')
    if ($o0 -ne '0/0/0') { throw 'precondizione' }
    Remove-Synthetic
    $fp0 = Footprint
    $o = Sql-Out $mig['forward'] -Write
    $applied = $true
    Check (-not (Sql-Failed $o) -and (Objects) -eq '1/3/5') 'C01 script della newsletter applicati al LAB (dal documento)'
    foreach ($f in @('registrazione.aspx', 'Page.master', 'App_Code\KeepStoreCookieCatalog.vb')) { Put-Site $f (Read-Repo $f) }
    Put-Site 'registrazione.aspx.vb' $stub

    # R01 casella presente, non spuntata, con etichetta
    $jar0 = Join-Path $tmp 'p0.txt'
    $page = Invoke-Http '/registrazione.aspx' $jar0
    $bt = [regex]::Match($page.Body, '<input\b[^>]*name="[^"]*cbNewsletter"[^>]*>')
    $bid = [regex]::Match($bt.Value, '\bid="([^"]*)"').Groups[1].Value
    Check ($page.Status -eq 200 -and $bt.Success -and $bt.Value -notmatch '\bchecked\b' -and $bid -ne '' -and $page.Body -match ('<label for="' + [regex]::Escape($bid) + '">[^<]*newsletter')) 'R01 registrazione: casella newsletter non spuntata con etichetta'
    # R02 finestra newsletter tolta dalla HOME
    $hp = Invoke-Http '/' $jar0
    Check ($hp.Status -eq 200 -and $hp.Body -notmatch 'ksNewsletterModal' -and $hp.Body -notmatch 'ks_newsletter_shown' -and $hp.Body -notmatch 'Iscrizione completata') 'R02 HOME senza la finestra newsletter'

    # R03 casella spuntata: account creato, iscritto con consenso verificato, stessa azienda
    $t1 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $r = Register $t1 $true
    Check ($r.Status -eq 302 -and $r.Location -match 'registrazioneok\.aspx') ('R03a casella spuntata: registrazione riuscita (' + $r.Status + ')')
    Check ((State $r.Mail) -eq '1|1/1/0/1/S/A') ('R03b casella spuntata: iscritto con consenso (' + (State $r.Mail) + ')')

    # R04 casella vuota: iscritto come oggi, consenso NON verificato
    $t2 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $r = Register $t2 $false
    Check ($r.Status -eq 302) ('R04a casella vuota: registrazione riuscita (' + $r.Status + ')')
    Check ((State $r.Mail) -eq '1|1/0/0/0/N/A') ('R04b casella vuota: iscritto senza consenso verificato (' + (State $r.Mail) + ')')

    # R05 / R06 indirizzo disiscritto prima (azione esplicita): casella vuota resta disiscritto, casella spuntata reiscrive
    $az = Get-Scalar ("SELECT AziendeId AS ksval FROM utenti WHERE Email = 'ks.nlweb." + $t1 + "@example.test';")
    $t3 = [Guid]::NewGuid().ToString('N').Substring(0, 8); $t4 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    foreach ($t in @($t3, $t4)) { $null = Invoke-Sql ("CALL NewsletterImposta(" + $az + ", 'ks.nlweb." + $t + "@example.test', 0, 'gestionale', 0, @r);") -Write }
    $r = Register $t3 $false
    Check ($r.Status -eq 302 -and (State $r.Mail) -eq '0|0/0/1/0/N/A') ('R05 disiscritto + casella vuota: resta disiscritto (' + (State $r.Mail) + ')')
    $r = Register $t4 $true
    Check ($r.Status -eq 302 -and (State $r.Mail) -eq '1|1/1/0/1/S/A') ('R06 disiscritto + casella spuntata: reiscritto con consenso (' + (State $r.Mail) + ')')

    # R08 consenso gia verificato (azione esplicita prima) + casella vuota: consenso invariato
    $t6 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $null = Invoke-Sql ("CALL NewsletterImposta(" + $az + ", 'ks.nlweb." + $t6 + "@example.test', 1, 'gestionale', 1, @r);") -Write
    $r = Register $t6 $false
    Check ($r.Status -eq 302 -and (State $r.Mail) -eq '1|1/1/0/1/S/A') ('R08 consenso gia verificato + casella vuota: invariato (' + (State $r.Mail) + ')')

    # R09 e-mail accettata dalla pagina ma rifiutata dalla routine: account creato, nessuna riga, registro senza l'indirizzo
    $log0 = Log-Text
    $t7 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $r = Register $t7 $true 'example.t1'
    $log1 = Log-Text; $added = if ($log1.Length -ge $log0.Length) { $log1.Substring($log0.Length) } else { $log1 }
    Check ($r.Status -eq 302 -and (Count-Users $r.Mail) -eq '1' -and (State $r.Mail) -eq '1|nessuna') ('R09a e-mail rifiutata dalla routine: account creato, nessuna iscrizione (' + $r.Status + ' ' + (State $r.Mail) + ')')
    Check ($added -match 'result=rejected' -and $added -notmatch '(?i)example|ks\.nlweb|@') 'R09b registro: esito rifiutato, senza indirizzo'

    # R10 guasto dopo l'iscrizione esplicita (ricalcolo che fallisce): tutto annullato, account creato, registro con il solo codice
    $mm = [regex]::Match($mig['forward'], '(?s)CREATE PROCEDURE `NewsletterRicalcola`(.*?END)\$\$')
    $inj = "DELIMITER `$`$`nDROP PROCEDURE IF EXISTS KsTestRicalcolaOrig`$`$`nCREATE PROCEDURE KsTestRicalcolaOrig" + $mm.Groups[1].Value + "`$`$`nDROP PROCEDURE IF EXISTS NewsletterRicalcola`$`$`n" +
           "CREATE PROCEDURE NewsletterRicalcola(IN parAziendeId int, IN parEmail varchar(254))`nBEGIN`n  IF parEmail LIKE 'ks.nlweb.guasto%' AND EXISTS (SELECT 1 FROM newsletter_iscritti WHERE AziendeId = parAziendeId AND Email = NewsletterEmail(parEmail) AND IscrittoDiretto = 1) THEN`n    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ks test guasto';`n  END IF;`n  CALL KsTestRicalcolaOrig(parAziendeId, parEmail);`nEND`$`$`nDELIMITER ;`n"
    $o = Sql-Out $inj -Write
    Check ($mm.Success -and -not (Sql-Failed $o)) 'C03 guasto iniettato nel ricalcolo (solo LAB)'
    $log0 = Log-Text
    $t8 = 'guasto' + [Guid]::NewGuid().ToString('N').Substring(0, 6)
    $r = Register $t8 $true
    $log1 = Log-Text; $added = if ($log1.Length -ge $log0.Length) { $log1.Substring($log0.Length) } else { $log1 }
    Check ($r.Status -eq 302 -and (Count-Users $r.Mail) -eq '1' -and (State $r.Mail) -eq '1|1/0/0/0/N/A') ('R10a guasto a meta: nessun consenso rimasto, account creato (' + $r.Status + ' ' + (State $r.Mail) + ')')
    Check ($added -match 'result=failed code=1644' -and $added -notmatch '(?i)guasto|example|@') 'R10b registro: solo il codice dell errore'
    $null = Invoke-Sql 'DROP PROCEDURE IF EXISTS KsTestRicalcolaOrig;' -Write

    # R07 routine assente (database non allineato): l'account si crea lo stesso
    Remove-Synthetic
    $o = Sql-Out ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $mig['rollback']) -Write
    $applied = -not (-not (Sql-Failed $o) -and (Objects) -eq '0/0/0')
    Check (-not $applied) 'C02 script della newsletter tolti dal LAB'
    $t5 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $r = Register $t5 $true
    Check ($r.Status -eq 302 -and $r.Location -match 'registrazioneok\.aspx' -and (Count-Users $r.Mail) -eq '1') ('R07 routine assente + casella spuntata: account creato e pagina di conferma (' + $r.Status + ')')
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    try { Remove-Synthetic } catch { $e2e.Add('pulizia') }
    try { $null = Invoke-Sql 'DROP PROCEDURE IF EXISTS KsTestRicalcolaOrig;' -Write } catch { }
    if ($applied) { $null = Sql-Out ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $mig['rollback']) -Write }
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } }
    try {
        $same = ((Objects) -eq '0/0/0')
        if ($fp0 -ne '') { $same = $same -and ((Footprint) -eq $fp0) }
        Check $same 'C99 LAB riportato allo stato di partenza (oggetti newsletter tolti, clienti come prima, file del sito rimessi)'
    } catch { $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0 -or $sourceFailed) { Write-Host ('NEWSLETTER_REGISTRATION FAIL: ' + $e2e.Count + ' controlli sul LAB' + $(if ($sourceFailed) { ' (e sorgenti)' } else { '' })); exit 1 }
Write-Host 'NEWSLETTER_REGISTRATION PASS'
