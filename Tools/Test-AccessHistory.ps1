[CmdletBinding()]
param([switch]$SkipMutants)

# SITE-ACCESS-HISTORY-1A. Storico di iscrizioni, accessi e ordini con l'indirizzo IP (tabella `log`).
# (A) sorgenti: il punto esatto di ogni chiamata (mai prima che l'operazione sia riuscita) e la pagina Privacy.
# (B) script veri di docs/ACCESSI_SITO_DB_SCRIPTS.md e classe vera KeepStoreAccessHistory su un MySQL privato e temporaneo, mai sul LAB condiviso.
# (C) mutanti su sorgenti e classe. Solo dati inventati; indirizzi riservati alla documentazione. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
$dll = Join-Path $root 'Bin\MySql.Data.dll'
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $root $rel), [Text.Encoding]::UTF8) -replace "`r`n", "`n") }
$src = @{ login = Read-Repo 'login.aspx.vb'; master = Read-Repo 'Page.master.vb'; reg = Read-Repo 'registrazione.aspx.vb'; order = Read-Repo 'ordine.aspx.vb'; privacy = Read-Repo 'privacy.aspx' }
$class = Read-Repo 'App_Code\KeepStoreAccessHistory.vb'
$doc = Read-Repo 'docs\ACCESSI_SITO_DB_SCRIPTS.md'
$fails = New-Object 'System.Collections.Generic.List[string]'
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }
function Get-Script([string]$k) { return [regex]::Match($doc, '(?s)## 20261228_SITE_ACCESS_HISTORY_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value }

# ---------------------------------------------------------------- (A)
function Test-Sources($s) {
    $bad = @()
    $rec = 'KeepStoreAccessHistory.Record(HttpContext.Current, KeepStoreAccessHistory.EventSignIn, historyCompanyId, historyLoginId, historyUtentiId)'
    $c = $s.login
    $renew = $c.IndexOf('KeepStoreSignInSessionRenew.TryRenewAfterSignIn('); $failed = $c.IndexOf("' Failed: si esce dal blocco")
    $hits = @([regex]::Matches($c, [regex]::Escape($rec)) | ForEach-Object { $_.Index })
    if ($hits.Count -ne 2 -or $hits[0] -lt $renew -or $hits[1] -gt $failed) { $bad += 'A1 accesso scritto fuori dai due rami riusciti' }
    if ([regex]::Matches($c, '(?s)SignInRenewOutcome\.(Renewed|NotSupported) Then\s+renewalFinished = True\s+' + [regex]::Escape($rec)).Count -ne 2) { $bad += 'A2 accesso non scritto in tutt''e due i rami riusciti' }
    if ($c.IndexOf('Dim historyLoginId') -gt $renew) { $bad += 'A3 identita presa dopo il rinnovo' }
    if ($s.master -notmatch 'TryRecordSuccessfulLogin\(current, account\.LoginId\)\s+KeepStoreAccessHistory\.Record\(current, KeepStoreAccessHistory\.EventDevice, companyId, account\.LoginId, account\.UtentiId\)') { $bad += 'A4 dispositivo ricordato' }
    if ($s.reg -notmatch '(?s)AggiungiLogin\(Session\("UTENTIID"\)\)\s+registeredLoginId = KeepStoreAccessHistory\.NewLoginId\(conn, tr, [^\n]+\n\s+stage = "commit"') { $bad += 'A5 accesso della registrazione non letto nella transazione' }
    if ($s.reg -notmatch '(?s)If Not added Then\s+Return\s+End If\s+''[^\n]*\n\s+KeepStoreAccessHistory\.Record\(HttpContext\.Current, KeepStoreAccessHistory\.EventRegistration, registeredCompanyId, registeredLoginId,') { $bad += 'A6 iscrizione' }
    if ($s.order -notmatch '(?s)"17-commit", "completed"\)\s+''[^\n]*\n\s+KeepStoreAccessHistory\.RecordOn\(conn, HttpContext\.Current,\s+If\(TipoDoc = KeepStoreGoogleCustomerReviews\.OrderDocumentType, KeepStoreAccessHistory\.EventOrder, KeepStoreAccessHistory\.EventQuote\),\s+orderIdentity\.CompanyId, CInt\(LoginId\), orderIdentity\.UtentiId, id\)') { $bad += 'A7 ordine' }
    if ($s.order -notmatch '(?s)If attempt Is Nothing Then.*?End If\s+''[^\n]*\n\s+KeepStoreAccessHistory\.Record\(HttpContext\.Current, KeepStoreAccessHistory\.EventCardStart, identity\.CompanyId, identity\.LoginId, identity\.UtentiId\)\s+Me\.SafeRedirect\("/bancasella\.aspx') { $bad += 'A8 carta pagata prima' }
    if ($s.privacy -match 'indirizzo IP e porta di connessione' -or $s.privacy -match 'storico di iscrizioni') { $bad += 'A9 pagina Privacy cambiata (decisione del PO: non si tocca)' }
    return $bad
}
$sourceBad = @(Test-Sources $src)
Check ($sourceBad.Count -eq 0) ('A sorgenti ' + ($sourceBad -join '; '))
Check ($class -notmatch '(?i)\b(DELETE|TRUNCATE)\b') 'A10 la classe non cancella mai'

# ---------------------------------------------------------------- (B)
$harness = @'
Imports System
Imports System.IO
Imports System.Web
Imports System.Web.Hosting
Imports MySql.Data.MySqlClient
Public Module KeepStoreLog
    Public Lines As New System.Collections.Generic.List(Of String)()
    Public Sub [Error](area As String, message As String, ex As Exception, context As HttpContext)
        Lines.Add(message)
    End Sub
End Module
Public Class FakeWorker
    Inherits SimpleWorkerRequest
    Public Sub New()
        MyBase.New("/", "C:\", "login.aspx", "", New StringWriter())
    End Sub
    Public Overrides Function GetRemoteAddress() As String
        Return "203.0.113.7"
    End Function
End Class
Module Harness
    Sub Say(name As String, ok As Boolean)
        Console.WriteLine(If(ok, "ok|", "NO|") & name)
    End Sub
    Function One(c As MySqlConnection, sql As String) As String
        Using q As New MySqlCommand(sql, c)
            Return Convert.ToString(q.ExecuteScalar())
        End Using
    End Function
    Sub Main(args As String())
        Dim context As New HttpContext(New FakeWorker())
        Using c As New MySqlConnection(args(1))
            c.Open()
            If args(0) = "vecchio" Then
                Dim wrote As Boolean = KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 1, 2, 3, 4)
                Say("C1 colonne assenti: niente riga e nessun errore a chi chiama", Not wrote AndAlso One(c, "SELECT COUNT(*) FROM `log`") = "0")
                Say("C2 funzione ferma: il secondo tentativo non riempie il registro", KeepStoreAccessHistory.IsPaused() AndAlso Not KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 1, 2, 3, 4) AndAlso KeepStoreLog.Lines.Count = 1)
                Say("C3 nessun indirizzo nel registro", Not String.Join(" ", KeepStoreLog.Lines).Contains("203.0.113"))
                Return
            End If
            Say("D1 ordine con il contesto della richiesta", KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 1, 2, 3, 4) AndAlso
                One(c, "SELECT CONCAT_WS('|', Ip, Evento, AziendeId, LoginId, UtentiId, DocumentiId, COALESCE(UserName, '-'), TIMESTAMPDIFF(MINUTE, DataOra, NOW())) FROM `log` WHERE ID = LAST_INSERT_ID()") = "203.0.113.7|Ordine|1|2|3|4|-|0")
            KeepStoreAccessHistory.Insert(c, KeepStoreAccessHistory.EventSignIn, 1, 2, 3, 0, "2001:db8:1111:2222:3333:4444:5555:6666", "51234")
            Say("D2 indirizzo lungo intero e porta", One(c, "SELECT CONCAT_WS('|', Ip, Porta, COALESCE(DocumentiId, '-')) FROM `log` WHERE ID = LAST_INSERT_ID()") = "2001:db8:1111:2222:3333:4444:5555:6666|51234|-")
            KeepStoreAccessHistory.Insert(c, KeepStoreAccessHistory.EventSignIn, 1, 0, 0, 0, "non-un-indirizzo", "70000")
            Say("D3 valori non validi: riga con i campi vuoti", One(c, "SELECT Ip IS NULL AND Porta IS NULL AND LoginId IS NULL AND UtentiId IS NULL FROM `log` WHERE ID = LAST_INSERT_ID()") = "1")
            Say("D4 porte", KeepStoreAccessHistory.ParsePort("65535") = 65535 AndAlso KeepStoreAccessHistory.ParsePort("65536") = 0 AndAlso KeepStoreAccessHistory.ParsePort("-1") = 0 AndAlso KeepStoreAccessHistory.ParsePort(Nothing) = 0)
            Say("D5 senza negozio non si scrive", Not KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 0, 2, 3, 4))
            Using t As MySqlTransaction = c.BeginTransaction()
                Say("D6 accesso della registrazione: uno solo", KeepStoreAccessHistory.NewLoginId(c, t, 10) = 100 AndAlso KeepStoreAccessHistory.NewLoginId(c, t, 11) = 0 AndAlso KeepStoreAccessHistory.NewLoginId(c, t, 12) = 0)
                t.Rollback()
            End Using
            One(c, "INSERT INTO `log` (Evento, DataOra) SELECT 'Accesso', NOW() - INTERVAL 40 MONTH FROM information_schema.COLUMNS LIMIT 50")
            Dim before As Integer = Integer.Parse(One(c, "SELECT COUNT(*) FROM `log`"))
            KeepStoreAccessHistory.Record(context, KeepStoreAccessHistory.EventSignIn, 1, 2, 3)
            KeepStoreAccessHistory.Record(context, KeepStoreAccessHistory.EventRegistration, 1, 2, 3)
            Say("D7 due righe nuove scritte dal percorso vero, le vecchie restano tutte", One(c, "SELECT COUNT(*) FROM `log`") = (before + 2).ToString() AndAlso One(c, "SELECT COUNT(*) FROM `log` WHERE DataOra < NOW() - INTERVAL 39 MONTH") = "50")
            Say("D8 storico di un accesso senza scheda cliente: usa il suo indice", One(c, "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_LoginId_DataOra' AND ((SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'LoginId') OR (SEQ_IN_INDEX = 2 AND COLUMN_NAME = 'DataOra'))") = "2")
            Dim rows As Integer = Integer.Parse(One(c, "SELECT COUNT(*) FROM `log`"))
            KeepStoreAccessHistory.Record(context, KeepStoreAccessHistory.EventSignIn, 1, 2, 3)
            Say("D9 stessa richiesta, stesso evento: una riga sola e chi chiama riceve si", KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 1, 2, 3, 4) AndAlso One(c, "SELECT COUNT(*) FROM `log`") = rows.ToString())
            Dim other As New HttpContext(New FakeWorker())
            KeepStoreAccessHistory.Record(other, KeepStoreAccessHistory.EventSignIn, 1, 2, 3)
            KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 1, 2, 3, 5)
            KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventQuote, 1, 2, 3, 4)
            KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 1, 9, 3, 4)
            KeepStoreAccessHistory.RecordOn(c, context, KeepStoreAccessHistory.EventOrder, 7, 2, 3, 4)
            Say("D10 richiesta nuova, documento, evento, accesso o negozio diverso: riga nuova", One(c, "SELECT COUNT(*) FROM `log`") = (rows + 5).ToString())
            Dim retry As New HttpContext(New FakeWorker())
            Using closed As New MySqlConnection(args(1))
                Say("D11 scrittura non riuscita: nessun segno, la seconda riprova e scrive", Not KeepStoreAccessHistory.RecordOn(closed, retry, KeepStoreAccessHistory.EventSignIn, 1, 2, 3, 0) AndAlso KeepStoreAccessHistory.RecordOn(c, retry, KeepStoreAccessHistory.EventSignIn, 1, 2, 3, 0) AndAlso One(c, "SELECT COUNT(*) FROM `log`") = (rows + 6).ToString())
            End Using
            Say("D12 ultimi accessi di un negozio: usa il suo indice", One(c, "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_AziendeId_DataOra' AND ((SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'AziendeId') OR (SEQ_IN_INDEX = 2 AND COLUMN_NAME = 'DataOra'))") = "2")
        End Using
    End Sub
End Module
'@
function Invoke-Harness([string]$classText, [string]$mode) {
    $work = Join-Path $env:TEMP ('ks-accesshistory-' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $work
    try {
        foreach ($d in Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter '*.dll') { Copy-Item -LiteralPath $d.FullName -Destination $work }
        # versioni delle librerie: quelle vere della cartella Bin (il sito le dichiara nella sua configurazione, che non sta nel repository)
        $connection = 'Server=.;Protocol=pipe;Pipe Name=' + $script:PmPipe + ';Uid=ks_prova;Database=taikun;SslMode=Disabled;AllowPublicKeyRetrieval=true'
        $binding = '<runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">'
        foreach ($d in Get-ChildItem -LiteralPath $work -Filter 'System.*.dll') {
            $n = [Reflection.AssemblyName]::GetAssemblyName($d.FullName)
            $token = -join ($n.GetPublicKeyToken() | ForEach-Object { $_.ToString('x2') })
            $binding += '<dependentAssembly><assemblyIdentity name="' + $n.Name + '" publicKeyToken="' + $token + '" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-' + $n.Version + '" newVersion="' + $n.Version + '"/></dependentAssembly>'
        }
        $binding += '</assemblyBinding></runtime>'
        [IO.File]::WriteAllText((Join-Path $work 'h.exe.config'), '<?xml version="1.0"?><configuration><startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup>' + $binding + '<connectionStrings><add name="EntropicConnectionString" connectionString="' + $connection + '"/></connectionStrings></configuration>', $utf8)
        [IO.File]::WriteAllText((Join-Path $work 'c.vb'), $classText, [Text.Encoding]::UTF8); [IO.File]::WriteAllText((Join-Path $work 'h.vb'), $harness, [Text.Encoding]::UTF8)
        $out = & $vbc /nologo /optionstrict- /optionexplicit+ /imports:Microsoft.VisualBasic /target:exe /r:System.dll /r:System.Core.dll /r:System.Data.dll /r:System.Configuration.dll /r:System.Web.dll ('/r:' + $dll) ('/out:' + (Join-Path $work 'h.exe')) `
            (Join-Path $work 'c.vb') (Join-Path $work 'h.vb') (Join-Path $root 'App_Code\KeepStoreClientIpFit.vb') (Join-Path $root 'App_Code\LoginAccessAuditRecorder.vb') 2>&1
        if ($LASTEXITCODE -ne 0) { return ('NO|compilazione ' + ((@($out) | Where-Object { $_ -match 'error' } | Select-Object -First 3) -join ' ')) }
        $ErrorActionPreference = 'Continue'   # un errore del programma di prova diventa testo, quindi FAIL
        return ((& (Join-Path $work 'h.exe') $mode $connection 2>&1 | ForEach-Object { [string]$_ }) -join "`n")
    } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
function Test-Harness([string]$text) { return @($text -split "`n" | Where-Object { $_ -notmatch '^ok\|' -and $_.Trim() -ne '' }) }
# Il database privato si chiama taikun: dello script cambia solo la riga dichiarata dell'account.
function Invoke-Script([string]$k, [string]$account = 'ks_prova') { return (Invoke-PrivateSql ((Get-Script $k).Replace("@ks_account_atteso = 'ks_taikun'", "@ks_account_atteso = '$account'")) -Write) }

try {
    Start-PrivateMySql 'taikun'
    $null = Invoke-PrivateSql ("CREATE TABLE ``log`` (ID int unsigned NOT NULL AUTO_INCREMENT, UserName varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL, DataOra timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP," +
        " Ip varchar(15) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL, Evento varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL, PRIMARY KEY (ID)) ENGINE=InnoDB DEFAULT CHARSET=latin1;" +
        "CREATE TABLE login (id int NOT NULL AUTO_INCREMENT PRIMARY KEY, UtentiId int, KEY (UtentiId)); INSERT INTO login VALUES (100, 10), (101, 11), (102, 11);") -Write
    $old = @(Test-Harness (Invoke-Harness $class 'vecchio'))
    Check ($old.Count -eq 0) ('B1 archivio non aggiornato ' + ($old -join ' '))
    foreach ($k in 'preflight', 'forward', 'verify', 'rollback') {
        $o = Invoke-Script $k 'ks_taikun'
        Check ($o -match 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI') ('B2 ' + $k + ' si ferma con un altro account')
    }
    Check ((Invoke-PrivateSql "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_NAME = 'log' AND TABLE_SCHEMA = 'taikun';") -match '\n5\s*$') 'B3 fermato: niente cambiato'
    Check ((Invoke-Script 'preflight') -match 'ACCESSI_PREFLIGHT_OK') 'B4 preflight'
    Check ((Invoke-Script 'verify') -match 'ACCESSI_VERIFY_DA_VERIFICARE') 'B5 verify prima del forward'
    $null = Invoke-PrivateSql 'ALTER TABLE `log` ADD COLUMN Porta int DEFAULT NULL;' -Write
    Check ((Invoke-Script 'forward') -match 'ACCESSI_FORWARD_OK') 'B6 forward da uno stato a meta'
    $again = Invoke-Script 'forward'
    Check ($again -match 'NIENTE_DA_FARE' -and $again -match 'ACCESSI_FORWARD_OK') 'B7 forward ripetuto'
    Check ((Invoke-Script 'verify') -match 'ACCESSI_VERIFY_OK') 'B8 verify'
    $new = @(Test-Harness (Invoke-Harness $class 'nuovo'))
    Check ($new.Count -eq 0) ('B9 classe vera ' + ($new -join ' '))
    Check ((Invoke-Script 'rollback') -match 'KEEPSTORE_STOP_STORICO_PRESENTE') 'B10 rollback fermo con lo storico'
    # B13: valore rimasto da una corsa precedente nella stessa finestra, conteggio fallito e client che prosegue: lo storico resta.
    $broken = (Get-Script 'rollback').Replace("@ks_account_atteso = 'ks_taikun'", "@ks_account_atteso = 'ks_prova'")
    Check ([regex]::Matches($broken, [regex]::Escape('(SELECT COUNT(*) FROM `log`)')).Count -eq 1) 'B13 punto del conteggio trovato'
    $forced = New-PrivateSqlClient; $forced.Arguments = $forced.Arguments.Replace(' --batch ', ' --batch --force ')
    $fp = [Diagnostics.Process]::Start($forced); $fo = $fp.StandardOutput.ReadToEndAsync(); $fe = $fp.StandardError.ReadToEndAsync()
    $fb = (New-Object Text.UTF8Encoding($false)).GetBytes("SET @ks_righe = 0;`n" + $broken.Replace('(SELECT COUNT(*) FROM `log`)', '(SELECT COUNT(*) FROM `log_manca`)'))
    $fp.StandardInput.BaseStream.Write($fb, 0, $fb.Length); $fp.StandardInput.Close(); $null = $fp.WaitForExit(120000); $forcedText = $fo.Result + "`n" + $fe.Result; $fp.Dispose()
    Check ($forcedText -match 'log_manca' -and $forcedText -match 'KEEPSTORE_STOP_STORICO_PRESENTE') 'B13 conteggio fallito: lo script si ferma da solo'
    Check ((Invoke-PrivateSql "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_NAME = 'log' AND TABLE_SCHEMA = 'taikun' AND COLUMN_NAME = 'UtentiId';") -match '\n1\s*$') 'B13 colonne intatte'

    # ------------------------------------------------------------ (C)
    if (-not $SkipMutants) {
        $sourceMutants = @(
            @{ Id = 'M1_PRIMA_DEL_RINNOVO'; F = 'login'; Old = '            Dim renewal As SignInRenewOutcome ='; New = "            KeepStoreAccessHistory.Record(HttpContext.Current, KeepStoreAccessHistory.EventSignIn, historyCompanyId, historyLoginId, historyUtentiId)`n            Dim renewal As SignInRenewOutcome =" },
            @{ Id = 'M2_CARTA_SENZA_RIGA'; F = 'order'; Old = 'KeepStoreAccessHistory.Record(HttpContext.Current, KeepStoreAccessHistory.EventCardStart'; New = 'KeepStoreAccessHistory.Skip(HttpContext.Current, KeepStoreAccessHistory.EventCardStart' })
        foreach ($m in $sourceMutants) {
            if (-not $src[$m.F].Contains($m.Old)) { Check $false ($m.Id + ' ancora assente'); continue }
            $copy = @{}; foreach ($key in $src.Keys) { $copy[$key] = $src[$key] }; $copy[$m.F] = $src[$m.F].Replace($m.Old, $m.New)
            Check (@(Test-Sources $copy).Count -gt 0) ('mutante visto ' + $m.Id)
        }
        $classMutants = @(
            @{ Id = 'M3_TORNA_A_CANCELLARE'; Old = '                RecordOn(connection, context, eventName, companyId, loginId, utentiId, 0)'; New = "                RecordOn(connection, context, eventName, companyId, loginId, utentiId, 0)`n                Using d As New MySqlCommand(""DELETE FROM ``log`` WHERE DataOra < NOW() - INTERVAL 12 MONTH"", connection)`n                    d.ExecuteNonQuery()`n                End Using" },
            @{ Id = 'M4_INDIRIZZO_CORTO'; Old = 'Private Const IpCapacity As Integer = 45'; New = 'Private Const IpCapacity As Integer = 15' },
            @{ Id = 'M5_PORTA_LIBERA'; Old = ' OrElse port > 65535'; New = '' },
            @{ Id = 'M6_SENZA_GUARDIA'; Old = 'If AlreadyWritten(context, requestKey) Then Return True'; New = '' },
            @{ Id = 'M7_CHIAVE_SENZA_DOCUMENTO'; Old = ' & "|" & documentId.ToString(CultureInfo.InvariantCulture)'; New = '' },
            @{ Id = 'M8_SEGNO_PRIMA_DI_SCRIVERE'; Old = '            Dim written As Boolean = Insert('; New = "            context.Items(requestKey) = True`n            Dim written As Boolean = Insert(" })
        foreach ($m in $classMutants) {
            if (-not $class.Contains($m.Old)) { Check $false ($m.Id + ' ancora assente'); continue }
            $null = Invoke-PrivateSql 'TRUNCATE TABLE `log`;' -Write
            $seen = @(Test-Harness (Invoke-Harness ($class.Replace($m.Old, $m.New)) 'nuovo'))
            Check ($seen.Count -gt 0 -and ($seen -join ' ') -notmatch 'compilazione') ('mutante visto ' + $m.Id)
        }
    }
    $null = Invoke-PrivateSql 'TRUNCATE TABLE `log`;' -Write
    Check ((Invoke-Script 'rollback') -match 'ACCESSI_ROLLBACK_OK') 'B11 rollback a tabella vuota'
    Check ((Invoke-PrivateSql "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = 'taikun' AND TABLE_NAME = 'log' AND INDEX_NAME <> 'PRIMARY';") -match '\n0\s*$') 'B12 rollback: nessun indice rimasto'
} catch { Check $false ('errore del test: ' + $_.Exception.Message) }
finally { $end = Stop-PrivateMySql; Check ($end -eq '') ('MySQL privato chiuso ' + $end) }
if ($fails.Count -gt 0) { Write-Host ('ACCESS_HISTORY FAIL=' + $fails.Count); exit 1 }
Write-Host 'ACCESS_HISTORY PASS'
exit 0
