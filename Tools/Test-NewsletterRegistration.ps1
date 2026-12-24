[CmdletBinding()]
param([switch]$SkipMutants, [switch]$SkipLab, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# NEWSLETTER-WEB-1B. Registrazione dal sito: casella "Voglio ricevere la newsletter" NON spuntata e non obbligatoria.
# Decisioni del PO: casella vuota = iscritto come oggi (utenti.NewsLetter = 1, consenso NON verificato); casella spuntata = iscrizione
# (NEWSLETTER-DOUBLE-OPTIN-1A: la casella spuntata manda l'e-mail di conferma; il consenso nasce solo alla conferma, Tools/Test-NewsletterConfirmation.ps1)
# esplicita con consenso (routine NewsletterImposta del database, origine registrazione_web), anche se l'indirizzo era disiscritto.
# Se la routine manca (database non ancora allineato) o rifiuta, l'account si crea lo stesso. Tolta la finestra newsletter di Page.master
# che diceva "Iscrizione completata" senza registrare nulla.
# (A) controlli del sorgente, (B) mutazioni, (C) prova reale sul sito LAB (https, 127.0.0.1, porta 18843) con il database LAB:
# usa gli oggetti newsletter gia presenti e li lascia identici oppure, se mancano, applica gli script dal documento e li toglie alla fine
# (NEWSLETTER-LAB-TESTS-1A, Tools/KeepStoreLabNewsletterState.ps1); registra clienti sintetici (@example.test) e li cancella.
# Sulla sola copia LAB il servizio esterno delle citta (CityRegistry) e sostituito da un valore fisso: dal LAB non e raggiungibile.
# REGISTRATION-EMAIL-TRIM-1A (S10-S12, M15-M21, R11-R16): il controllo "Email gia esistente" cerca l'e-mail come si salva (spazi ai lati tolti,
# minuscole) anche fra le vecchie salvate con spazi, nella sola azienda; i controlli dei doppioni tolgono i parametri del comando condiviso
# (prima chi compilava la P.IVA non si registrava: "Parameter '?Piva' has already been defined" inghiottito in silenzio).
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
    uniq = Read-Repo 'App_Code\KeepStoreEmailUniqueness.vb'
    ipfit = Read-Repo 'App_Code\KeepStoreClientIpFit.vb'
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
    # S03 con la casella spuntata si chiede la conferma via e-mail (il consenso nasce solo alla conferma), con azienda ed e-mail della registrazione
    $call = [regex]::Match($c, '(?s)If Me\.cbNewsletter\.Checked Then\s+(.*?)End If')
    if (-not $call.Success) { $fail.Add('S03 chiamata non condizionata alla casella') }
    elseif ($call.Groups[1].Value -notmatch 'RequestNewsletterConfirmation\(registeredCompanyId, registeredEmail\)') { $fail.Add('S03 la casella non chiede la conferma con azienda ed e-mail della registrazione') }
    $s = [regex]::Match($c, '(?s)Private Sub RequestNewsletterConfirmation\(.*?End Sub').Value
    if ($s -eq '') { $fail.Add('S03 manca RequestNewsletterConfirmation') }
    else {
        if ($s -notmatch '(?s)Catch ex As Exception\s+KeepStoreLog\.') { $fail.Add('S04 errore non tollerato o non registrato') }
        if ($s -match 'Throw') { $fail.Add('S04 errore rilanciato') }
        if ($s -match 'KeepStoreLog\.[A-Za-z]+\([^\r\n]*email') { $fail.Add('S05 e-mail nel registro') }
        if ($s -match 'ex\.Message|ex\.ToString|KeepStoreLog\.Error') { $fail.Add('S05 eccezione nel registro') }
    }
    if ($c -match '"NewsletterImposta"') { $fail.Add('S09 la registrazione scrive ancora il consenso senza conferma') }
    # S06 ordine: dopo l'account creato, prima della e-mail di conferma
    $iAdd = $c.IndexOf('Dim added As Boolean = AggiungiUtente(codice)', [StringComparison]::Ordinal)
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
    # REGISTRATION-EMAIL-TRIM-1A. S10 il controllo dei doppioni cerca l'e-mail come si salva, anche fra le vecchie con spazi ai lati, nella sola azienda
    $ce = [regex]::Match($c, '(?s)Public Sub ControllaEmail\(.*?End Sub').Value
    if ($ce -notmatch '(?s)^Public Sub ControllaEmail\([^\r\n]*\r?\n(\s*''[^\r\n]*\r?\n)*\s*cmd\.Parameters\.Clear\(\)') { $fail.Add('S10 ControllaEmail non toglie per primi i parametri dei controlli precedenti') }
    # AUTH-EMAIL-UNIQUE-1A: il controllo e quello unico del sito (App_Code/KeepStoreEmailUniqueness.vb), con l'e-mail come si salva
    if ($ce -notmatch 'KeepStoreEmailUniqueness\.IsTaken\(conn, Nothing, aziendaId, RegistrationEmail\(\), 0\)' -or $ce -match 'tbEmail\.Text') { $fail.Add('S10 ControllaEmail senza il controllo unico con RegistrationEmail()') }
    if ([string]$f.uniq -notmatch "u\.AziendeId = @KsEmailCompany" -or [string]$f.uniq -notmatch "TRIM\(COALESCE\(NULLIF\(TRIM\(l\.email\), ''\), u\.Email\)\)") { $fail.Add('S10 controllo unico senza azienda o senza TRIM') }
    # S11 ControllaPIVA: parametri dei controlli precedenti tolti prima di aggiungere ?Piva (il connettore rifiuta un nome doppio)
    $cp = [regex]::Match($c, '(?s)Public Sub ControllaPIVA\(.*?End Sub').Value
    if ($cp -notmatch '(?s)cmd\.Parameters\.Clear\(\)\s*\r?\n\s*cmd\.CommandText = "Select id from vlogin where AziendeID=\?aziendaId and \(Piva=\?Piva \)"' -or $cp -notmatch 'AddWithValue\("\?aziendaId", aziendaId\)') { $fail.Add('S11 ControllaPIVA senza Clear prima dei parametri o senza azienda come parametro') }
    # S12 una sola trasformazione dell'e-mail per controllo e scritture (Newutenti, Newlogin, newsletter)
    if ($c -notmatch '(?s)Private Function RegistrationEmail\(\) As String\s*\r?\n\s*Return Me\.tbEmail\.Text\.ToString\.Trim\.ToLower\s*\r?\n\s*End Function') { $fail.Add('S12 RegistrationEmail assente o diversa da Trim.ToLower') }
    if ([regex]::Matches($c, 'AddWithValue\("\?parEmail", RegistrationEmail\(\)\)').Count -ne 2 -or $c -notmatch 'registeredEmail = RegistrationEmail\(\)') { $fail.Add('S12 una scrittura dell e-mail non usa RegistrationEmail()') }
    if ($c -match 'AddWithValue\("\?parEmail", Me\.tbEmail\.Text') { $fail.Add('S12 scrittura grezza dell e-mail rimasta') }
    # REGISTRATION-LOGIN-INSERT-1A. S13 cliente, indirizzo, rapporto e accesso in una transazione; commit solo dopo l'accesso; rollback sull'errore
    $au = [regex]::Match($c, '(?s)Public Function AggiungiUtente\(.*?End Function').Value
    $iBegin = $au.IndexOf('conn.BeginTransaction()', [StringComparison]::Ordinal); $iNew = $au.IndexOf('cmd.CommandText = "Newutenti"', [StringComparison]::Ordinal)
    $iLogin = $au.IndexOf('AggiungiLogin(Session("UTENTIID"))', [StringComparison]::Ordinal); $iCommit = $au.IndexOf('tr.Commit()', [StringComparison]::Ordinal)
    if ($iBegin -lt 0 -or $iNew -lt $iBegin -or $iLogin -lt 0 -or $iCommit -lt $iLogin -or $au -notmatch '(?s)Catch ex As Exception\s+Try\s+tr\.Rollback\(\)') { $fail.Add('S13 transazione assente, commit prima dell accesso o rollback mancante') }
    # S14 nessun errore inghiottito nelle scritture dell'indirizzo e dell'accesso
    $ai = [regex]::Match($c, '(?s)Public Sub AggiungiUtenteIndirizzo\(.*?End Sub').Value
    $al = [regex]::Match($c, '(?s)Public Sub AggiungiLogin\(.*?End Sub').Value
    if ($ai -eq '' -or $al -eq '' -or $ai -match 'Catch' -or $al -match 'Catch') { $fail.Add('S14 errore dell indirizzo o dell accesso inghiottito') }
    # S15 limiti delle routine controllati prima della transazione, sugli stessi valori che si salvano
    $lp = [regex]::Match($c, '(?s)Private Function RegistrationLengthProblem\(\).*?End Function').Value
    foreach ($need in @('"Nome utente", Me.tbUsername.Text.ToString.Trim.ToLower, 50)', '"Email", RegistrationEmail(), 50)', 'Me.tbTelefono.Text).ToString.ToUpper, 20)', '"Cellulare", Me.tbCellulare.Text.ToString.ToUpper, 20)', '"Fax", Me.tbFax.Text.ToString.ToUpper, 20)', 'Me.tbNomeCognome.Text).ToString.ToUpper, 50)', '"Zona", Me.tbZona.Text.ToString.ToUpper, 50)')) {
        if ($lp.IndexOf($need, [StringComparison]::Ordinal) -lt 0) { $fail.Add('S15 limite mancante: ' + $need) }
    }
    $iLen = $au.IndexOf('RegistrationLengthProblem()', [StringComparison]::Ordinal)
    if ($iLen -lt 0 -or $iLen -gt $iBegin) { $fail.Add('S15 limiti non controllati prima della transazione') }
    # S16 registro senza il testo di MySQL (puo contenere i valori inseriti)
    foreach ($ln in ($c -split "`n")) { if ($ln -match 'Registrazione (annullata|interrotta)' -and ($ln -match 'ex\.Message|ex\.ToString' -or $ln -notmatch ', Nothing, HttpContext\.Current\)')) { $fail.Add('S16 eccezione nel registro della registrazione') } }
    if ([regex]::Match($c, '(?s)Private Shared Function DescribeRegistrationError\(.*?End Function').Value -match '\.Message') { $fail.Add('S16 testo dell errore nel registro') }
    # S17 (REGISTRATION-IP-LENGTH-1A) IP dell'accesso: calcolato prima di costruire Newlogin; capacita letta dal database con un comando proprio, nello schema della connessione
    $iIp = $al.IndexOf('Dim clientIp As Object = RegistrationClientIp()', [StringComparison]::Ordinal); $iNl = $al.IndexOf('cmd.CommandText = "Newlogin"', [StringComparison]::Ordinal)
    $rc = [regex]::Match($c, '(?s)Private Function ReadNewloginIpCapacity\(\).*?End Function').Value
    if ($iIp -lt 0 -or $iNl -lt $iIp -or $al -notmatch 'AddWithValue\("\?parUltimoIp", clientIp\)' -or $rc -notmatch 'New MySqlCommand\(' -or $rc -match '\bcmd\.(CommandText|Parameters|Execute)' -or $rc -notmatch 'SPECIFIC_SCHEMA = DATABASE\(\)' -or $rc -notmatch "ROUTINE_TYPE = 'PROCEDURE'" -or $c -notmatch 'KeepStoreClientIpFit\.Fit\(') { $fail.Add('S17 IP dell accesso senza capacita letta dal database con un comando proprio') }
    # S18 il redirect di una registrazione riuscita non e registrato come errore
    if ($c -notmatch '(?s)Catch ex As System\.Threading\.ThreadAbortException\s+''[^\r\n]*\r?\n\s+Catch ex As Exception\s+''[^\r\n]*\r?\n\s+KeepStoreLog\.Error\("registrazione", "Registrazione interrotta') { $fail.Add('S18 catch esterno senza esclusione del redirect') }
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
        @{ Id = 'M04_WRONG_COMPANY'; File = 'code'; Old = 'RequestNewsletterConfirmation(registeredCompanyId, registeredEmail)'; New = 'RequestNewsletterConfirmation(1, registeredEmail)' },
        @{ Id = 'M06_RETHROW'; File = 'code'; Old = 'KeepStoreLog.Info("newsletter-conferma", "result=failed code=" & ex.GetType().Name)'; New = 'KeepStoreLog.Info("newsletter-conferma", "result=failed code=" & ex.GetType().Name) : Throw' },
        @{ Id = 'M12_LOG_EXCEPTION'; File = 'code'; Old = '"result=failed code=" & ex.GetType().Name)'; New = '"result=failed " & ex.Message)' },
        @{ Id = 'M14_DIRECT_CONSENT'; File = 'code'; Old = 'RequestNewsletterConfirmation(registeredCompanyId, registeredEmail)'; New = 'RequestNewsletterConfirmation(registeredCompanyId, registeredEmail) : Dim ksDirect As String = "NewsletterImposta"' },
        @{ Id = 'M07_MODAL_KEPT'; File = 'master'; Old = '</form>'; New = '<div id="ksNewsletterModal"></div></form>' },
        @{ Id = 'M08_CATALOG_KEY_KEPT'; File = 'catalog'; Old = 'Keys("showPopup")'; New = 'Keys("showPopup", "ks_newsletter_shown")' },
        @{ Id = 'M15_EMAIL_RAW'; File = 'code'; Old = 'IsTaken(conn, Nothing, aziendaId, RegistrationEmail(), 0)'; New = 'IsTaken(conn, Nothing, aziendaId, Me.tbEmail.Text, 0)' },
        @{ Id = 'M16_NO_TRIM'; File = 'uniq'; Old = "TRIM(COALESCE(NULLIF(TRIM(l.email), ''), u.Email))"; New = "COALESCE(NULLIF(TRIM(l.email), ''), u.Email)" },
        @{ Id = 'M17_NO_COMPANY'; File = 'uniq'; Old = 'u.AziendeId = @KsEmailCompany AND '; New = '' },
        @{ Id = 'M19_PIVA_NO_CLEAR'; File = 'code'; Old = "cmd.Parameters.Clear()`r`n            cmd.CommandText = ""Select id from vlogin where AziendeID=?aziendaId and (Piva"; New = "cmd.CommandText = ""Select id from vlogin where AziendeID=?aziendaId and (Piva" },
        @{ Id = 'M20_WRITE_RAW'; File = 'code'; Old = 'registeredEmail = RegistrationEmail()'; New = 'registeredEmail = Me.tbEmail.Text' },
        @{ Id = 'M22_COMMIT_EARLY'; File = 'code'; Old = 'stage = "indirizzo"'; New = 'tr.Commit() : stage = "indirizzo"' },
        @{ Id = 'M23_ADDRESS_CATCH'; File = 'code'; Old = 'cmd.CommandText = "Newutentiindirizzi"'; New = 'cmd.CommandText = "Newutentiindirizzi" : Try : Catch ex As Exception : End Try' },
        @{ Id = 'M24_PHONE_25'; File = 'code'; Old = 'Me.tbTelefono.Text).ToString.ToUpper, 20)'; New = 'Me.tbTelefono.Text).ToString.ToUpper, 25)' },
        @{ Id = 'M25_LOG_MESSAGE'; File = 'code'; Old = '"Registrazione annullata al passo " & stage & ": " & DescribeRegistrationError(ex)'; New = '"Registrazione annullata al passo " & stage & ": " & ex.Message' },
        @{ Id = 'M26_NO_SCHEMA'; File = 'code'; Old = 'SPECIFIC_SCHEMA = DATABASE() AND '; New = '' },
        @{ Id = 'M27_SHARED_CMD'; File = 'code'; Old = 'declared = q.ExecuteScalar()'; New = 'declared = cmd.ExecuteScalar()' },
        @{ Id = 'M21_TOLOWER_INVARIANT'; File = 'code'; Old = 'Return Me.tbEmail.Text.ToString.Trim.ToLower'; New = 'Return Me.tbEmail.Text.ToString.Trim.ToLowerInvariant' }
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
# ---------------------------------------------------------------- (A2) REGISTRATION-IP-LENGTH-1A: quale IP salvare (funzione pura compilata, casi limite e mutazioni)
function Test-IpFit([string]$src) {
    $fails = New-Object Collections.Generic.List[string]
    $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
    $opt = New-Object CodeDom.Compiler.CompilerParameters
    $opt.GenerateInMemory = $true; $opt.CompilerOptions = '/optionexplicit+ /optionstrict+'
    [void]$opt.ReferencedAssemblies.Add('System.dll')
    $res = $provider.CompileAssemblyFromSource($opt, $src); $provider.Dispose()
    if ($res.Errors.HasErrors) { $fails.Add('U00 compilazione'); return ,$fails }
    $t = $res.CompiledAssembly.GetType('KeepStoreClientIpFit')
    $eff = $t.GetMethod('EffectiveCapacity'); $fit = $t.GetMethod('Fit')
    $ip28 = '2001:db8:85a3::8a2e:370:7334'; $ip45 = '0000:0000:0000:0000:0000:ffff:255.255.255.255'; $ip46 = $ip45 + '9'; $ip50 = 'fe80:ffff:ffff:ffff:ffff:ffff:ffff:ffff%2147483647'
    $capCases = @(@('U01 sconosciuta', $null, 15), @('U02 NULL', [DBNull]::Value, 15), @('U03 capacita 6 rispettata', [long]6, 6), @('U04 oltre la colonna', [long]50, 45), @('U05 45', [long]45, 45), @('U06 non numerica', 'abc', 15), @('U07 zero', [long]0, 15))
    foreach ($k in $capCases) { $v = $eff.Invoke($null, [object[]]@(,$k[1])); if ($v -ne $k[2]) { $fails.Add($k[0] + ' = ' + $v) } }
    $fitCases = @(@('U10 IPv4 di 15 su 15', '255.255.255.255', 15, '255.255.255.255'), @('U11 16 su 15', '1234:5678::abcd1', 15, $null), @('U12 IPv6 su 45', $ip28, 45, $ip28), @('U13 zona di 50 su 50', $ip50, 50, $null), @('U14 ::1 su 15', '::1', 15, '::1'), @('U15 7 su 6', '1.2.3.4', 6, $null), @('U16 vuoto', '', 45, $null), @('U17 45 su 45', $ip45, 45, $ip45), @('U18 46 su 45', $ip46, 45, $null))
    foreach ($k in $fitCases) { $v = $fit.Invoke($null, [object[]]@($k[1], $k[2])); if ($v -ne $k[3]) { $fails.Add($k[0] + ' = ' + $v) } }
    return ,$fails
}
$ipFails = Test-IpFit ([string]$files.ipfit)
if ($ipFails.Count -gt 0) { foreach ($x in $ipFails) { Write-Host ('  FAIL ' + $x) }; $sourceFailed = $true } else { Write-Host '  ok   scelta dell IP: casi limite' }
if (-not $SkipMutants -and $ipFails.Count -eq 0) {
    $ipMutants = @(
        @{ Id = 'MF1_NO_COLUMN_CAP'; Old = ' OrElse normalizedIp.Length > ColumnCapacity'; New = '' },
        @{ Id = 'MF2_UNKNOWN_45'; Old = 'Public Const UnknownCapacity As Integer = 15'; New = 'Public Const UnknownCapacity As Integer = 45' },
        @{ Id = 'MF3_NO_MIN'; Old = 'Return CInt(Math.Min(value, CLng(ColumnCapacity)))'; New = 'Return CInt(value)' },
        @{ Id = 'MF4_SMALL_TO_15'; Old = 'OrElse value <= 0 Then'; New = 'OrElse value < 7 Then' }
    )
    $ipSurvived = @()
    foreach ($mu in $ipMutants) {
        $s = [string]$files.ipfit
        if ($s.IndexOf($mu.Old, [StringComparison]::Ordinal) -lt 0) { $ipSurvived += ($mu.Id + ' (non trovata)'); continue }
        if ((Test-IpFit ($s.Replace($mu.Old, $mu.New))).Count -eq 0) { $ipSurvived += $mu.Id }
    }
    if ($ipSurvived.Count -gt 0) { Write-Host ('NEWSLETTER_REGISTRATION FAIL mutanti dell IP sopravvissuti: ' + ($ipSurvived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti dell IP uccisi: ' + $ipMutants.Count)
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
$docOpt = Read-Repo 'docs\NEWSLETTER_OPTIN_DB_SCRIPTS.md'
foreach ($k in @('forward', 'rollback')) {
    $mm = [regex]::Match($docOpt, '(?s)## 20261130_NEWSLETTER_OPTIN_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if (-not $mm.Success) { throw ('script delle conferme non trovato nel documento: ' + $k) }
    $mig['opt_' + $k] = ($mm.Groups[1].Value -replace '\r\n', "`n")
}
function Sql-Out([string]$sql, [switch]$Write) { return ((@(Invoke-Sql $sql -Write:$Write) | ForEach-Object { [string]$_ }) -join "`n") }
function Sql-Failed([string]$o) { return ($o -match '(?m)^stderr:' -or $o -match 'ERROR \d+' -or $o -notmatch 'client exit=0') }
function Footprint { return (Get-Scalar "SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', Id, COALESCE(Email, ''), COALESCE(NewsLetter, -1)))), 0)) AS ksval FROM utenti WHERE COALESCE(Email, '') NOT LIKE 'ks.nlweb.%@example.t%';") }
function Remove-Synthetic {
    # il trigger IndirizziPredefiniti_Del vieta di cancellare l'ultimo indirizzo di un cliente che esiste: prima i clienti, poi i LORO indirizzi (id raccolti prima)
    $sql = "CREATE TEMPORARY TABLE ks_nlweb_ids AS SELECT id FROM utenti WHERE Email LIKE 'ks.nlweb.%@example.t%';" +
           " DELETE FROM login WHERE UtentiId IN (SELECT id FROM ks_nlweb_ids);" +
           " DELETE FROM utentirapporto WHERE UtenteId IN (SELECT id FROM ks_nlweb_ids);" +
           " DELETE FROM utenti WHERE id IN (SELECT id FROM ks_nlweb_ids);" +
           " DELETE FROM utentiindirizzi WHERE UtenteId IN (SELECT id FROM ks_nlweb_ids);" +
           " DROP TEMPORARY TABLE ks_nlweb_ids;"
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti';") -eq '1') { $sql += " DELETE FROM newsletter_iscritti WHERE Email LIKE 'ks.nlweb.%@example.t%';" }
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme';") -eq '1') { $sql += " DELETE FROM newsletter_conferme WHERE Email LIKE 'ks.nlweb.%@example.t%';" }
    $null = Invoke-Sql $sql -Write
}
# Stato del cliente e della riga newsletter: NewsLetter|Iscritto/IscrittoDiretto/DisiscrittoEsplicito/ConsensoVerificato/DataConsenso/stessa azienda
function State([string]$mail) {
    return (Get-Scalar ("SELECT CONCAT_WS('|', (SELECT GROUP_CONCAT(u.NewsLetter) FROM utenti u WHERE u.Email = '" + $mail + "'), COALESCE((SELECT CONCAT_WS('/', n.Iscritto, n.IscrittoDiretto, n.DisiscrittoEsplicito, n.ConsensoVerificato, IF(n.DataConsenso IS NULL, 'N', 'S'), IF(n.AziendeId = (SELECT MAX(u.AziendeId) FROM utenti u WHERE u.Email = '" + $mail + "'), 'A', 'X')) FROM newsletter_iscritti n WHERE n.Email = '" + $mail + "'), 'nessuna')) AS ksval;"))
}
$logFile = Join-Path $SitePath 'App_Data\Logs\newsletter-conferma.log'
function Log-Text { if (Test-Path -LiteralPath $logFile) { return [IO.File]::ReadAllText($logFile) } else { return '' } }
# richieste di conferma dell'indirizzo, in ordine: U usata / A annullata / - no (vuoto se nessuna)
function Conf([string]$mail) { return (Get-Scalar ("SELECT COALESCE(GROUP_CONCAT(CONCAT(IF(DataUso IS NULL, '-', 'U'), IF(DataAnnullo IS NULL, '-', 'A')) ORDER BY Id), '') AS ksval FROM newsletter_conferme WHERE Email = '" + $mail + "';")) }
function Count-Users([string]$mail) { return (Get-Scalar ("SELECT COUNT(*) AS ksval FROM utenti WHERE Email = '" + $mail + "';")) }

# file del sito LAB: copia del candidato (registrazione.aspx.vb con il servizio delle citta sostituito), originali rimessi alla fine
$siteFiles = @('registrazione.aspx', 'registrazione.aspx.vb', 'App_Code\KeepStoreEmailUniqueness.vb', 'App_Code\KeepStoreClientIpFit.vb', 'Page.master', 'App_Code\KeepStoreCookieCatalog.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'App_Code\TenantEmailTransportContracts.vb')
# LAB-WRITERS-REST-1A: lucchetto comune prima di ogni accesso al LAB (questo test cambia l'account di prova o le tabelle di accesso).
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, $utf8) }
$stub = $files.code
$stub = $stub.Replace('LoginAccessAuditRecorder.NormalizeClientIp(Me.Request.UserHostAddress)', 'LoginAccessAuditRecorder.NormalizeClientIp("2001:db8:85a3:0:0:8a2e:370:7334")')
$stub = $stub.Replace('cityRegistry.GetCitiesFromPostcodeCode(cap)', 'KsLabCityStub("name_city", "NAPOLI")').Replace('cityRegistry.GetProvinceFromCity(citta)', 'KsLabCityStub("abbreviation", "NA")')
$iEnd = $stub.LastIndexOf('End Class', [StringComparison]::Ordinal)
$stub = $stub.Substring(0, $iEnd) + "Private Shared Function KsLabCityStub(ByVal col As String, ByVal v As String) As DataSet`r`nDim ds As New DataSet()`r`nDim t As DataTable = ds.Tables.Add()`r`nt.Columns.Add(col)`r`nt.Rows.Add(v)`r`nReturn ds`r`nEnd Function`r`n" + $stub.Substring($iEnd)

. (Join-Path $PSScriptRoot 'KeepStoreLabNewsletterState.ps1')
$nl = $null
$fp0 = ''
function Register([string]$tag, [bool]$box, [string]$domain = 'example.test', [string]$mailIn = '', [string]$piva = '', [hashtable]$extra = @{}) {
    $jar = Join-Path $tmp ('r' + $tag + '.txt')
    $p = Invoke-Http '/registrazione.aspx' $jar
    if ($p.Status -ne 200) { return [pscustomobject]@{ Status = $p.Status; Location = 'GET'; Box = ''; Body = '' } }
    $pre = 'ctl00$MainContent$'; $n = Get-FieldName $p.Body 'tbCap'; if ($n -ne '') { $pre = $n.Substring(0, $n.Length - 5) }
    if ($piva -ne '') {
        # REGISTRATION-EMAIL-TRIM-1A: cliente azienda (postback del pulsante "Azienda": compaiono P.IVA e dati della fattura elettronica)
        $f = New-FullFormFile $p.Body @{ '__EVENTTARGET' = ($pre + 'rTipoAzienda'); '__EVENTARGUMENT' = ''; ($pre + 'tipo') = 'rTipoAzienda' }
        $p = Invoke-Http '/registrazione.aspx' $jar $f '/registrazione.aspx'
        if ($p.Status -ne 200 -or $p.Body -notmatch 'tbPartitaIva') { return [pscustomobject]@{ Status = $p.Status; Location = 'AZIENDA'; Box = ''; Body = '' } }
    }
    $boxTag = [regex]::Match($p.Body, '<input\b[^>]*name="[^"]*cbNewsletter"[^>]*>')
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
    if ($mailIn -ne '') { $mail = $mailIn }
    $word = 'Kx' + [Guid]::NewGuid().ToString('N').Substring(0, 12)
    $set = @{ ($pre + 'btRegistrati') = 'REGISTRATI'; ($pre + 'tbNomeCognome') = 'KSNLWEB PROVA'; ($pre + 'tbRagioneSociale') = 'KSNLWEB PROVA'; ($pre + 'tbCodiceFiscale') = $cf; ($pre + 'tbIndirizzo') = 'VIA PROVA 1'
        ($pre + 'tbTelefono') = '0810000000'; ($pre + 'tbUsername') = ('ksnlweb' + $tag); ($pre + 'tbPassword') = $word; ($pre + 'tbPasswordConferma') = $word
        ($pre + 'tbEmail') = $mail; ($pre + 'tbEmailConferma') = $mail; ($pre + 'cbPrivacy') = 'on'; ($pre + 'cbCondizioniVendita') = 'on' }
    if ($piva -ne '') {
        $set[($pre + 'tbPartitaIva')] = $piva; $set[($pre + 'tbCsdi')] = 'KSTST01'
        # in modalita azienda alcuni campi non sono nella pagina (per esempio nome e cognome): un valore inviato per un campo non mostrato
        # fa fallire la convalida degli eventi di ASP.NET, quindi si inviano solo i campi presenti
        foreach ($k in @($set.Keys)) { if ($k -ne ($pre + 'btRegistrati') -and $p2.Body.IndexOf(('name="' + $k + '"'), [StringComparison]::Ordinal) -lt 0) { $set.Remove($k) } }
    }
    foreach ($k in $extra.Keys) { $set[($pre + $k)] = $extra[$k] }
    $f = New-FullFormFile $p2.Body $set
    $r = Invoke-Http '/registrazione.aspx' $jar $f '/registrazione.aspx'
    if ($env:KS_NL_DUMP -and $r.Status -ne 302) { [IO.File]::WriteAllText(($env:KS_NL_DUMP + '.' + $tag + '.html'), $r.Body, $utf8) }
    return [pscustomobject]@{ Status = $r.Status; Location = $r.Location; Box = $boxTag.Value; Mail = $mail; Body = $r.Body; User = ('ksnlweb' + $tag); Jar = $jar; Set = $set }
}
# REGISTRATION-EMAIL-TRIM-1A: login con quel nome utente (0 = registrazione rifiutata) ed e-mail salvate in utenti e login, tra parentesi quadre per vedere spazi e maiuscole
function Logins([string]$user) { return (Get-Scalar ("SELECT COUNT(*) AS ksval FROM login WHERE UserName = '" + $user + "';")) }
function Saved([string]$user) { return (Get-Scalar ("SELECT CONCAT('[', COALESCE((SELECT u.Email FROM utenti u JOIN login l ON l.UtentiId = u.Id WHERE l.UserName = '" + $user + "' LIMIT 1), 'N'), '][', COALESCE((SELECT l.email FROM login l WHERE l.UserName = '" + $user + "' LIMIT 1), 'N'), ']') AS ksval;")) }
function Rejected($r) { return ($r.Status -eq 200 -and $r.Body -match 'Email gi(\u00e0|&#224;|&agrave;) esistente' -and (Logins $r.User) -eq '0') }
function Why($r) { return ('stato ' + $r.Status + ', messaggio ' + ($r.Body -match 'Email gi(\u00e0|&#224;|&agrave;) esistente') + ', login ' + (Logins $r.User)) }
function New-Piva { return ('0' + ([Math]::Abs([Guid]::NewGuid().GetHashCode()) % 10000000000).ToString('0000000000')) }
# REGISTRATION-LOGIN-INSERT-1A: nuovo invio dello stesso modulo dalla pagina restituita (stessa sessione); conteggi delle tabelle scritte da una registrazione;
# registro del sito della pagina (area registrazione)
function Resubmit($r) {
    $f = New-FullFormFile $r.Body $r.Set
    $x = Invoke-Http '/registrazione.aspx' $r.Jar $f '/registrazione.aspx'
    return [pscustomobject]@{ Status = $x.Status; Location = $x.Location; Body = $x.Body; User = $r.User; Mail = $r.Mail; Jar = $r.Jar; Set = $r.Set }
}
# REGISTRATION-IP-LENGTH-1A: Newlogin del LAB ricreata con lo stesso testo (impronta del corpo verificata) e il parametro dell'IP a 15 o 45
$newloginMd5 = 'f895860bf0e5b028f923920a13b5e8e5'
$newlogin0 = ''   # stato trovato all'inizio: alla fine si rimette quello (NEWSLETTER-LAB-TESTS-1A)
function Newlogin-State { return (Get-Scalar "SELECT CONCAT(MD5(r.ROUTINE_DEFINITION), '/', p.CHARACTER_MAXIMUM_LENGTH) AS ksval FROM information_schema.ROUTINES r JOIN information_schema.PARAMETERS p ON p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.PARAMETER_NAME = 'parUltimoIp' WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Newlogin' AND r.ROUTINE_TYPE = 'PROCEDURE';") }
function Set-NewloginIpLength([int]$len) {
    if (-not ((Newlogin-State) -like ($newloginMd5 + '/*'))) { throw 'Newlogin del LAB diversa da quella attesa: non la tocco' }
    # corpo e parametri letti dal LAB (nessun testo della routine scritto qui), solo la lunghezza dell'IP cambia
    $hex = Get-Scalar "SELECT HEX(ROUTINE_DEFINITION) AS ksval FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'Newlogin' AND ROUTINE_TYPE = 'PROCEDURE';"
    $bytes = New-Object byte[] ($hex.Length / 2); for ($x = 0; $x -lt $bytes.Length; $x++) { $bytes[$x] = [Convert]::ToByte($hex.Substring($x * 2, 2), 16) }
    $body = [Text.Encoding]::UTF8.GetString($bytes)
    $params = Get-Scalar "SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', DTD_IDENTIFIER) ORDER BY ORDINAL_POSITION SEPARATOR ', ') AS ksval FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Newlogin' AND ROUTINE_TYPE = 'PROCEDURE';"
    $params = [regex]::Replace($params, 'parUltimoIp varchar\(\d+\)', ('parUltimoIp varchar(' + $len + ')'))
    if ($params -notmatch ('parUltimoIp varchar\(' + $len + '\)') -or $body -notmatch '^BEGIN') { throw 'Newlogin del LAB non leggibile' }
    $nl = "`n"
    $sql = "SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';" + $nl + 'SET NAMES utf8mb3;' + $nl + 'DROP PROCEDURE IF EXISTS Newlogin;' + $nl + 'DELIMITER $$' + $nl +
        'CREATE PROCEDURE Newlogin(' + $params + ')' + $nl + $body + '$$' + $nl + 'DELIMITER ;' + $nl
    return (Sql-Out $sql -Write)
}
function UltimoIp([string]$user) { return (Get-Scalar ("SELECT COALESCE(l.UltimoIp, '<NULL>') AS ksval FROM login l WHERE l.UserName = '" + $user + "' LIMIT 1;")) }
function Totals {
    # una sola lettura (ogni chiamata aspetta il turno del LAB)
    $parts = foreach ($t in @('utenti', 'login', 'utentiindirizzi', 'utentirapporto', 'logoperazioni', 'newsletter_iscritti', 'newsletter_conferme')) { "'" + $t + "=', (SELECT COUNT(*) FROM " + $t + ')' }
    return (Get-Scalar ('SELECT CONCAT(' + ($parts -join ", '/', ") + ') AS ksval;'))
}
$regLog = Join-Path $SitePath 'App_Data\Logs\registrazione.log'
function RegLog { if (Test-Path -LiteralPath $regLog) { return [IO.File]::ReadAllText($regLog) } else { return '' } }

try {
    $nl = Enter-NewsletterLab 'ks.nlweb.%@example.test'
    Check ($nl.Mode -ne '') ('C00 oggetti newsletter del LAB tutti presenti o tutti assenti (' + $nl.Objects + ' ' + $nl.Mode + ')')
    if ($nl.Mode -eq '') { throw 'precondizione' }
    Remove-Synthetic
    $fp0 = Footprint
    if ($nl.Mode -eq 'assenti') {
        $nl.Applied = $true
        $o = Sql-Out $mig['forward'] -Write
        $o2 = Sql-Out $mig['opt_forward'] -Write
        $okScripts = (-not (Sql-Failed $o) -and -not (Sql-Failed $o2) -and (Get-NlObjects) -eq '2/6/5')
        Check $okScripts 'C01 script della newsletter e delle conferme applicati al LAB (dal documento)'
        if (-not $okScripts) { throw 'script non applicati' }
    }
    foreach ($f in @('registrazione.aspx', 'App_Code\KeepStoreEmailUniqueness.vb', 'App_Code\KeepStoreClientIpFit.vb', 'Page.master', 'App_Code\KeepStoreCookieCatalog.vb', 'App_Code\NewsletterConfirmationService.vb', 'App_Code\KeepStoreEmailTemplate.vb', 'App_Code\TenantEmailTransportContracts.vb')) { Put-Site $f (Read-Repo $f) }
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

    # R03 casella spuntata: account creato, richiesta di conferma aperta, NESSUN consenso (nasce solo alla conferma dal link). Il sito LAB e in modalita
    # cattura (KeepStoreTestIsolation, misurato il 30/11/2026): l'e-mail e intercettata, non spedita, e risulta inviata. Link e conferma: Tools/Test-NewsletterConfirmation.ps1.
    $log0 = Log-Text
    $t1 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $r = Register $t1 $true
    $log1 = Log-Text; $added = if ($log1.Length -ge $log0.Length) { $log1.Substring($log0.Length) } else { $log1 }
    Check ($r.Status -eq 302 -and $r.Location -match 'registrazioneok\.aspx') ('R03a casella spuntata: registrazione riuscita (' + $r.Status + ')')
    Check ((State $r.Mail) -eq '1|1/0/0/0/N/A' -and (Conf $r.Mail) -eq '--') ('R03b casella spuntata: richiesta di conferma, nessun consenso (' + (State $r.Mail) + ' ' + (Conf $r.Mail) + ')')
    Check ($added -match 'result=sent' -and $added -notmatch '(?i)example|ks\.nlweb|@') 'R03c registro: e-mail di conferma inviata (catturata sul LAB), senza indirizzo'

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
    Check ($r.Status -eq 302 -and (State $r.Mail) -eq '0|0/0/1/0/N/A' -and (Conf $r.Mail) -eq '--') ('R06 disiscritto + casella spuntata: resta disiscritto fino alla conferma (' + (State $r.Mail) + ' ' + (Conf $r.Mail) + ')')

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
    Check ($r.Status -eq 302 -and (Count-Users $r.Mail) -eq '1' -and (State $r.Mail) -eq '1|nessuna' -and (Conf $r.Mail) -eq '') ('R09a e-mail rifiutata dalla routine: account creato, nessuna iscrizione (' + $r.Status + ' ' + (State $r.Mail) + ')')
    Check ($added -match 'result=rejected' -and $added -notmatch '(?i)example|ks\.nlweb|@') 'R09b registro: esito rifiutato, senza indirizzo'

    # REGISTRATION-EMAIL-TRIM-1A. R11-R16: il controllo "Email gia esistente" vede la stessa e-mail che si salva; chi compila la P.IVA si registra.
    Remove-Synthetic
    $g = [Guid]::NewGuid().ToString('N').Substring(0, 6)
    $m11 = 'ks.nlweb.d' + $g + '@example.test'
    $r = Register ('d' + $g + 'a') $false 'example.test' $m11
    Check ($r.Status -eq 302 -and (Logins $r.User) -eq '1') ('R11a primo cliente con l indirizzo: creato (' + $r.Status + ')')
    $r = Register ('d' + $g + 'b') $false 'example.test' ('  ' + $m11 + ' ')
    Check (Rejected $r) ('R11b stesso indirizzo con spazi ai lati in entrambi i campi: "Email gia esistente", nessun nuovo account (' + (Why $r) + ')')
    $r = Register ('d' + $g + 'c') $false 'example.test' $m11.ToUpperInvariant()
    Check (Rejected $r) ('R12 stesso indirizzo in maiuscolo: rifiutato (' + (Why $r) + ')')
    $m13 = 'ks.nlweb.e' + $g + '@example.test'
    $r = Register ('e' + $g + 'a') $false 'example.test' $m13
    $null = Invoke-Sql ("UPDATE login SET email = CONCAT(email, ' ') WHERE UserName = '" + $r.User + "';") -Write
    $r = Register ('e' + $g + 'b') $false 'example.test' $m13
    Check (Rejected $r) ('R13 indirizzo salvato in passato con uno spazio finale: il nuovo con l indirizzo pulito e rifiutato (' + (Why $r) + ')')
    $m14 = 'ks.nlweb.f' + $g + '@example.test'
    $r = Register ('f' + $g + 'a') $false 'example.test' ('  ' + $m14.ToUpperInvariant().Replace('KS.NLWEB', 'Ks.NlWeb') + '  ')
    $saved = Saved $r.User
    Check ($r.Status -eq 302 -and $saved -ceq ('[' + $m14 + '][' + $m14 + ']')) ('R14 indirizzo nuovo con spazi e maiuscole: creato e salvato pulito e minuscolo in utenti e login (' + $saved + ')')
    $m15 = 'ks.nlweb.g' + $g + '@example.test'
    $r = Register ('g' + $g + 'a') $false 'example.test' $m15 (New-Piva)
    Check ($r.Status -eq 302 -and $r.Location -match 'registrazioneok\.aspx' -and (Logins $r.User) -eq '1') ('R15 azienda con P.IVA: registrata, utente e login creati (' + $r.Status + ' ' + $r.Location + ')')
    $r = Register ('g' + $g + 'b') $false 'example.test' (' ' + $m11) (New-Piva)
    Check (Rejected $r) ('R16 azienda con P.IVA e un indirizzo gia usato: "Email gia esistente" (' + (Why $r) + ')')
    # AUTH-EMAIL-UNIQUE-1A. R17 un account con l'e-mail solo nell'anagrafica (login.email vuota) occupa l'indirizzo
    $m17 = 'ks.nlweb.h' + $g + '@example.test'
    $r = Register ('h' + $g + 'a') $false 'example.test' $m17
    $null = Invoke-Sql ("UPDATE login SET email = NULL WHERE UserName = '" + $r.User + "';") -Write
    $r = Register ('h' + $g + 'b') $false 'example.test' $m17
    Check (Rejected $r) ('R17 indirizzo presente solo nell anagrafica di un account: rifiutato (' + (Why $r) + ')')
    # R18 blocco dell'azienda tenuto da un'altra connessione: la registrazione aspetta e poi chiede di riprovare, nessun account
    $azLab = Get-Scalar ("SELECT u.AziendeId AS ksval FROM utenti u WHERE u.Email = '" + $m17 + "' LIMIT 1;")
    $hold = Join-Path $env:TEMP ('ks-hold-' + $g + '.sql')
    [IO.File]::WriteAllText($hold, "SELECT GET_LOCK(CONCAT('ks-email-', $azLab, '-', MD5(DATABASE())), 0) AS preso; DO SLEEP(15);", $utf8)
    $job = Start-Job -ScriptBlock { param($t, $f) & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $t -SqlFile $f 2>&1 } -ArgumentList (Join-Path $root 'Tools\Invoke-KeepStoreLabSql.ps1'), $hold
    Start-Sleep -Seconds 4
    $m18 = 'ks.nlweb.i' + $g + '@example.test'
    $r = Register ('i' + $g + 'a') $false 'example.test' $m18
    $busy = ($r.Status -eq 200 -and $r.Body -match 'Il sistema e occupato, riprova' -and (Logins $r.User) -eq '0')
    $held = (@(Receive-Job -Job (Wait-Job $job)) -join ' ') -match 'preso\s+1'
    Remove-Job $job -Force; Remove-Item -LiteralPath $hold -Force -ErrorAction SilentlyContinue
    Check ($held -and $busy) ('R18 blocco dell azienda tenuto altrove: "riprova", nessun account (stato ' + $r.Status + ', blocco preso ' + $held + ')')
    $r = Register ('i' + $g + 'b') $false 'example.test' $m18
    Check ($r.Status -eq 302 -and (Logins $r.User) -eq '1' -and (Get-Scalar ("SELECT IS_FREE_LOCK(CONCAT('ks-email-', $azLab, '-', MD5(DATABASE()))) AS ksval;")) -eq '1') 'R18b blocco libero: registrazione riuscita e nessun blocco rimasto'
    Remove-Synthetic

    # REGISTRATION-LOGIN-INSERT-1A. R19 la scrittura dell'accesso (login) fallisce: tutto annullato (clienti, accessi, indirizzi, rapporti, registro operazioni,
    # newsletter), messaggio, nessuna conferma; il registro del sito annota l'errore senza il testo di MySQL (che puo contenere i valori inseriti)
    $t0 = Totals; $l0 = (RegLog).Length
    $null = Invoke-Sql "DROP TRIGGER IF EXISTS KsTestLoginFail; CREATE TRIGGER KsTestLoginFail BEFORE INSERT ON login FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ks test login fail';" -Write
    $trg = Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'KsTestLoginFail';"
    $m19 = 'ks.nlweb.k' + $g + '@example.test'
    $r = Register ('k' + $g + 'a') $true 'example.test' $m19
    $null = Invoke-Sql 'DROP TRIGGER IF EXISTS KsTestLoginFail;' -Write
    $t1 = Totals; $lg = (RegLog).Substring([Math]::Min($l0, (RegLog).Length))
    Check ($trg -eq '1' -and $r.Status -eq 200 -and $r.Body -match 'errore durante la registrazione' -and $t1 -eq $t0 -and $t0 -match '^(\w+=\d+/){6}\w+=\d+$') ('R19 accesso non scritto: tutto annullato, messaggio, nessuna conferma (stato ' + $r.Status + ', tabelle ' + $t0 + ' -> ' + $t1 + ')')
    Check ($lg -match '\| ERROR \|' -and $lg -notmatch 'ks test login fail' -and $lg.IndexOf($m19, [StringComparison]::OrdinalIgnoreCase) -lt 0 -and $lg.IndexOf($r.User, [StringComparison]::OrdinalIgnoreCase) -lt 0) 'R19p errore annotato nel registro del sito senza testo di MySQL, e-mail o nome utente'
    # R19c stessa sessione, stesso modulo, di nuovo (senza guasto): il pulsante c'e ancora e la registrazione riesce
    $r = Resubmit $r
    Check ($r.Status -eq 302 -and (Logins $r.User) -eq '1' -and (Count-Users $m19) -eq '1') ('R19c nuovo invio dalla pagina dell errore: registrazione riuscita (stato ' + $r.Status + ')')
    # R22 la scrittura dell'indirizzo fallisce: prima l'errore era inghiottito e la registrazione proseguiva; ora tutto annullato
    $t0 = Totals
    $null = Invoke-Sql "DROP TRIGGER IF EXISTS KsTestAddressFail; CREATE TRIGGER KsTestAddressFail BEFORE INSERT ON utentiindirizzi FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ks test address fail';" -Write
    $m22 = 'ks.nlweb.p' + $g + '@example.test'
    $r = Register ('p' + $g) $false 'example.test' $m22
    $null = Invoke-Sql 'DROP TRIGGER IF EXISTS KsTestAddressFail;' -Write
    $t1 = Totals
    Check ($r.Status -eq 200 -and $r.Body -match 'errore durante la registrazione' -and $t1 -eq $t0 -and $t0 -match '^(\w+=\d+/){6}\w+=\d+$') ('R22 indirizzo non scritto: tutto annullato e messaggio (stato ' + $r.Status + ', tabelle ' + $t0 + ' -> ' + $t1 + ')')
    # R20 nome utente di 51 caratteri (il limite di 50 del modulo vale solo nel browser): rifiutato prima di scrivere; R20b 50 caratteri: accettato
    $m20 = 'ks.nlweb.l' + $g + '@example.test'
    $r = Register ('l' + $g + ('x' * 37)) $false 'example.test' $m20
    $c20 = Count-Users $m20
    Check ($r.Status -eq 200 -and $r.Body -match 'al massimo 50 caratteri' -and $c20 -eq '0') ('R20 nome utente troppo lungo: messaggio e nessun cliente (stato ' + $r.Status + ', clienti ' + $c20 + ')')
    $r = Register ('l' + $g + ('x' * 36)) $false 'example.test' $m20
    Check ($r.Status -eq 302 -and $r.User.Length -eq 50 -and (Logins $r.User) -eq '1') ('R20b nome utente di 50 caratteri: registrazione riuscita (stato ' + $r.Status + ')')
    # R21 e-mail di 59 caratteri (la colonna ne tiene 50): rifiutata con un messaggio, non piu una pagina muta; R21b 50 caratteri: accettata
    $m21 = 'ks.nlweb.m' + $g + ('y' * 30) + '@example.test'
    $r = Register ('m' + $g) $false 'example.test' $m21
    $c21 = Count-Users $m21
    Check ($r.Status -eq 200 -and $r.Body -match 'al massimo 50 caratteri' -and $c21 -eq '0') ('R21 e-mail troppo lunga: messaggio e nessun cliente (stato ' + $r.Status + ', clienti ' + $c21 + ')')
    $m21b = 'ks.nlweb.n' + $g + ('z' * 21) + '@example.test'
    $r = Register ('n' + $g) $false 'example.test' $m21b
    Check ($r.Status -eq 302 -and $m21b.Length -eq 50 -and (Count-Users $m21b) -eq '1') ('R21b e-mail di 50 caratteri: registrazione riuscita (stato ' + $r.Status + ')')
    # R23 telefono di 21 caratteri (la scheda indirizzo ne tiene 20): prima cliente creato senza indirizzo; ora messaggio e nessun cliente
    $m23 = 'ks.nlweb.q' + $g + '@example.test'
    $r = Register ('q' + $g) $false 'example.test' $m23 '' @{ 'tbTelefono' = ('3' * 21) }
    $c23 = Count-Users $m23
    Check ($r.Status -eq 200 -and $r.Body -match 'al massimo 20 caratteri' -and $c23 -eq '0') ('R23 telefono troppo lungo: messaggio e nessun cliente (stato ' + $r.Status + ', clienti ' + $c23 + ')')
    Remove-Synthetic

    # REGISTRATION-IP-LENGTH-1A. R24-R25 sulla copia LAB l'indirizzo del visitatore e un IPv6 di documentazione (28 caratteri normalizzato)
    $ip6 = '2001:db8:85a3::8a2e:370:7334'
    $newlogin0 = Newlogin-State
    if ($newlogin0 -eq ($newloginMd5 + '/45')) { $null = Set-NewloginIpLength 15 }
    $st = Newlogin-State
    Check ($st -eq ($newloginMd5 + '/15')) ('R24a Newlogin del LAB come attesa, parametro a 15 (' + $st + ')')
    $r = Register ('r' + $g) $false 'example.test' ('ks.nlweb.r' + $g + '@example.test')
    $u = UltimoIp $r.User
    Check ($r.Status -eq 302 -and (Logins $r.User) -eq '1' -and $u -eq '<NULL>') ('R24 parametro a 15: registrazione riuscita, IP non salvato (stato ' + $r.Status + ', IP ' + $u + ')')
    if ($st -eq ($newloginMd5 + '/15')) {
        $null = Set-NewloginIpLength 45
        $st = Newlogin-State
        Check ($st -eq ($newloginMd5 + '/45')) ('R25a Newlogin del LAB a 45 con lo stesso corpo (' + $st + ')')
        $r = Register ('s' + $g) $false 'example.test' ('ks.nlweb.s' + $g + '@example.test')
        $u = UltimoIp $r.User
        $null = Set-NewloginIpLength 15
        Check ($r.Status -eq 302 -and (Logins $r.User) -eq '1' -and $u -eq $ip6) ('R25 parametro a 45: IPv6 salvato intero (stato ' + $r.Status + ', IP ' + $u + ')')
        $st = Newlogin-State
        $r = Register ('t' + $g) $false 'example.test' ('ks.nlweb.t' + $g + '@example.test')
        Check ($st -eq ($newloginMd5 + '/15') -and $r.Status -eq 302 -and (Logins $r.User) -eq '1') ('R25b Newlogin rimessa com era e registrazione riuscita dopo il ripristino (' + $st + ', stato ' + $r.Status + ')')
    }
    Remove-Synthetic

    # R10 routine delle conferme assente (database non allineato): l'account si crea lo stesso, il registro dice il codice. Gli oggetti del LAB non si toccano:
    # la sola copia LAB del servizio chiama un nome che non esiste, quindi l'errore di MySQL e quello vero (1305).
    $svc = Read-Repo 'App_Code\NewsletterConfirmationService.vb'
    $svcAbsent = $svc.Replace('New MySqlCommand("NewsletterConfermaRichiedi"', 'New MySqlCommand("NewsletterConfermaRichiediKsAssente"')
    Check ($svcAbsent -cne $svc -and (Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterConfermaRichiediKsAssente';") -eq '0') 'C03 copia LAB del servizio con una routine che non esiste'
    Put-Site 'App_Code\NewsletterConfirmationService.vb' $svcAbsent
    $log0 = Log-Text
    $t8 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $r = Register $t8 $true
    $log1 = Log-Text; $added = if ($log1.Length -ge $log0.Length) { $log1.Substring($log0.Length) } else { $log1 }
    Check ($r.Status -eq 302 -and $r.Location -match 'registrazioneok\.aspx' -and (Count-Users $r.Mail) -eq '1' -and (State $r.Mail) -eq '1|1/0/0/0/N/A' -and (Get-Scalar ("SELECT COUNT(*) AS ksval FROM newsletter_conferme WHERE Email = '" + $r.Mail + "';")) -eq '0') ('R10a routine delle conferme assente: account creato, pagina di conferma, nessuna richiesta ne consenso (' + $r.Status + ' ' + (State $r.Mail) + ')')
    Check ($added -match 'result=failed code=(1305|0)\s' -and $added -notmatch '(?i)example|@') 'R10b registro: solo il codice dell errore (1305, o 0 dal connettore senza pool: AUTH-EMAIL-UNIQUE-1A)'

    # R07 solo se gli oggetti li ha messi il test: tolti tutti (tabelle, routine, trigger), la registrazione riesce lo stesso
    if ($nl.Applied) {
        Remove-Synthetic
        Put-Site 'App_Code\NewsletterConfirmationService.vb' $svc
        foreach ($k in @('opt_rollback', 'rollback')) { Invoke-NlWrite ("SET @KeepStoreConfirmDropNewsletterOptin = 1; SET @KeepStoreConfirmDropNewsletter = 1;`n" + $mig[$k]) }
        $nl.Applied = $false
        Check ((Get-NlObjects) -eq '0/0/0') 'C02 script della newsletter tolti dal LAB'
        $t5 = [Guid]::NewGuid().ToString('N').Substring(0, 8)
        $r = Register $t5 $true
        Check ($r.Status -eq 302 -and $r.Location -match 'registrazioneok\.aspx' -and (Count-Users $r.Mail) -eq '1') ('R07 oggetti newsletter assenti + casella spuntata: account creato e pagina di conferma (' + $r.Status + ')')
    }
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    try { if ($null -ne $nl -and $nl.Mode -ne '') { Remove-Synthetic } } catch { $e2e.Add('pulizia') }
    if ($null -ne $nl -and $nl.Mode -ne '') {
        try { $null = Invoke-Sql 'DROP TRIGGER IF EXISTS KsTestLoginFail; DROP TRIGGER IF EXISTS KsTestAddressFail;' -Write } catch { }
        try {
            $len = [regex]::Match($newlogin0, '^' + $newloginMd5 + '/(15|45)$').Groups[1].Value
            if ($len -ne '' -and (Newlogin-State) -ne $newlogin0) { $null = Set-NewloginIpLength ([int]$len) }
            if ($newlogin0 -ne '') { Check ((Newlogin-State) -eq $newlogin0) ('C97 Newlogin come all''inizio (' + $newlogin0.Substring($newlogin0.Length - 2) + ')') }
        } catch { $e2e.Add('ripristino Newlogin') }
    }
    foreach ($f in $siteFiles) { try { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } } catch { Write-Host ('  FAIL file del sito non rimesso: ' + $f); $e2e.Add('file') } }
    try {
        if ($null -ne $nl -and $nl.Before -ne '') {
            $diff = Exit-NewsletterLab $nl @(("SET @KeepStoreConfirmDropNewsletterOptin = 1;`n" + $mig['opt_rollback']), ("SET @KeepStoreConfirmDropNewsletter = 1;`n" + $mig['rollback']))
            Check ($diff -eq '') ('C98 oggetti e dati newsletter del LAB identici a prima (diversi: ' + $diff + ')')
        }
        $same = ((Get-Scalar "SELECT COUNT(*) AS ksval FROM utenti WHERE Email LIKE 'ks.nlweb.%';") -eq '0')
        if ($fp0 -ne '') { $same = $same -and ((Footprint) -eq $fp0) }
        Check $same 'C99 nessun cliente di prova, clienti come prima, file del sito rimessi'
    } catch { Write-Host ('  FAIL C99 ' + $_.Exception.Message); $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0 -or $sourceFailed) { Write-Host ('NEWSLETTER_REGISTRATION FAIL: ' + $e2e.Count + ' controlli sul LAB' + $(if ($sourceFailed) { ' (e sorgenti)' } else { '' })); exit 1 }
Write-Host 'NEWSLETTER_REGISTRATION PASS'
