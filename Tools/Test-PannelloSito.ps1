[CmdletBinding()]
param([switch]$SkipMutants)

# SITE-CONTROL-PANEL-1A e SITE-SALES-MODE-1A. Le impostazioni del sito scelte dal gestionale (tabella aziende_ecommerce).
# (A) classe vera KeepStoreSiteSettings con lettore e orologio finti, tutto in UN processo: due database, scadenza, richieste insieme, errori.
# (B) script veri di docs/PANNELLO_SITO_DB_SCRIPTS.md su un MySQL privato e temporaneo (KeepStorePrivateMySql.ps1), mai sul LAB condiviso.
# (C) la stessa classe legge quel MySQL: tabella assente, colonna assente, colore, colonna tolta.
# Mutanti sulla classe e sugli script. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
$classPath = Join-Path $root 'App_Code\KeepStoreSiteSettings.vb'
$docPath = Join-Path $root 'docs\PANNELLO_SITO_DB_SCRIPTS.md'
$dll = Join-Path $root 'Bin\MySql.Data.dll'
$fails = New-Object 'System.Collections.Generic.List[string]'
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $fails.Add($name) } }
foreach ($p in @($classPath, $docPath, $dll)) { if (-not (Test-Path -LiteralPath $p)) { Write-Host ('PANNELLO_SITO FAIL: assente ' + (Split-Path -Leaf $p)); exit 1 } }
$class = [IO.File]::ReadAllText($classPath)
$doc = [IO.File]::ReadAllText($docPath, $utf8) -replace "`r`n", "`n"
$names = @('preflight', 'forward', 'verify', 'dati', 'rollback')
function Get-Script([string]$d, [string]$k) { return [regex]::Match($d, '(?s)## 20261225_SITE_SALES_MODE_1A_' + $k + '\.sql\n\n```sql\n(.*?)```').Groups[1].Value }

$harness = @'
Imports System
Imports System.Collections.Generic
Imports System.Threading
Module Harness
    Dim reads As Integer
    Dim T0 As New DateTime(2026, 12, 25, 10, 0, 0, DateTimeKind.Utc)
    Function Fixed(color As String) As Func(Of Dictionary(Of Integer, String))
        Return Function()
                   Interlocked.Increment(reads)
                   Dim d As New Dictionary(Of Integer, String)()
                   d(1) = color
                   Return d
               End Function
    End Function
    Function Broken() As Dictionary(Of Integer, String)
        Interlocked.Increment(reads)
        Throw New TimeoutException()
    End Function
    Function Slow() As Dictionary(Of Integer, String)
        Interlocked.Increment(reads)
        Thread.Sleep(300)
        Dim d As New Dictionary(Of Integer, String)()
        d(1) = "#222222"
        Return d
    End Function
    Sub Say(name As String, ok As Boolean)
        Console.WriteLine(If(ok, "ok|", "NO|") & name)
    End Sub
    Function V(scope As String, reader As Func(Of Dictionary(Of Integer, String)), minutes As Double) As String
        Return KeepStoreSiteSettings.ValueFor(scope, 1, reader, T0.AddMinutes(minutes))
    End Function
    Function Together(scope As String, minutes As Double) As List(Of String)
        Dim seen As New List(Of String)()
        Dim gate As New ManualResetEvent(False)
        Dim threads As New List(Of Thread)()
        For i As Integer = 1 To 40
            Dim th As New Thread(Sub()
                                     gate.WaitOne()
                                     Dim r As String = V(scope, AddressOf Slow, minutes)
                                     SyncLock seen
                                         seen.Add(r)
                                     End SyncLock
                                 End Sub)
            th.Start()
            threads.Add(th)
        Next
        gate.Set()
        For Each th As Thread In threads
            th.Join()
        Next
        Return seen
    End Function
    Function Main(args As String()) As Integer
        If args.Length > 0 Then
            Console.Write("[" & KeepStoreSiteSettings.AccentColorForCompany(1) & "|" & KeepStoreSiteSettings.AccentColorForCompany(2) & "]")
            Return 0
        End If
        Say("due database con la stessa azienda", V("a", Fixed("#111111"), 0) = "#111111" AndAlso V("b", Fixed("#222222"), 0) = "#222222" AndAlso V("a", Fixed("#333333"), 1) = "#111111")
        reads = 0
        Say("entro 2 minuti nessuna lettura", V("a", Fixed("#444444"), 1.9) = "#111111" AndAlso reads = 0)
        Say("dopo 2 minuti il colore nuovo", V("a", Fixed("#444444"), 2.1) = "#444444" AndAlso reads = 1)
        Say("errore passeggero: resta l'ultimo colore", V("a", AddressOf Broken, 5) = "#444444")
        reads = 0
        Say("dopo un errore si riprova dopo 60 secondi, non prima", V("a", AddressOf Broken, 5.9) = "#444444" AndAlso reads = 0 AndAlso V("a", AddressOf Broken, 6.1) = "#444444" AndAlso reads = 1)
        Say("errore che dura oltre 15 minuti: nessun colore", V("a", AddressOf Broken, 17) = "#444444" AndAlso V("a", AddressOf Broken, 18.2) = "")
        Say("poi torna da solo", V("a", Fixed("#555555"), 20) = "#555555")
        Say("mai letto e in errore: nessun colore", V("c", AddressOf Broken, 0) = "")
        Say("azienda senza colore, id non valido, database ignoto", KeepStoreSiteSettings.ValueFor("a", 2, Fixed("#1"), T0.AddMinutes(20)) = "" AndAlso KeepStoreSiteSettings.ValueFor("a", 0, Fixed("#1"), T0) = "" AndAlso V("", Fixed("#1"), 0) = "")
        reads = 0
        Dim cold As List(Of String) = Together("d", 0)
        Say("40 richieste insieme a freddo: 1 lettura, stesso colore", reads = 1 AndAlso cold.Count = 40 AndAlso cold.TrueForAll(Function(x) x = "#222222"))
        V("e", Fixed("#666666"), 0)
        reads = 0
        Dim warm As List(Of String) = Together("e", 3)
        Say("40 richieste insieme alla scadenza: 1 lettura, mai senza colore", reads = 1 AndAlso warm.TrueForAll(Function(x) x = "#222222" OrElse x = "#666666") AndAlso warm.Contains("#666666"))
        Return 0
    End Function
End Module
Public Class StorefrontSeoTenantContext
    Public Shared Function ConfiguredDatabaseScopeKey() As String
        Return "vero"
    End Function
End Class
'@
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-pannello-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $work)
function Build-Class([string]$text, [string]$name) {
    $d = Join-Path $work $name; [void](New-Item -ItemType Directory -Path $d)
    [IO.File]::WriteAllText((Join-Path $d 'c.vb'), $text); [IO.File]::WriteAllText((Join-Path $d 'h.vb'), $harness)
    foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $root 'Bin') -Filter '*.dll' | Where-Object { $_.Name -match '^(MySql\.Data|System\.|BouncyCastle|Google\.Protobuf|K4os|ZstdSharp|Microsoft\.)' })) { Copy-Item -LiteralPath $f.FullName -Destination $d }
    $exe = Join-Path $d 'h.exe'
    $out = & $vbc /nologo /optionstrict+ /optionexplicit+ /target:exe /r:System.dll /r:System.Data.dll /r:System.Configuration.dll /r:System.Web.dll ('/r:' + $dll) "/out:$exe" (Join-Path $d 'c.vb') (Join-Path $d 'h.vb')
    if ($LASTEXITCODE -ne 0) { throw ('non compila: ' + (($out | Select-Object -Last 4) -join ' ')) }
    return $exe
}
function Get-Bad([string]$exe) { return @(@(& $exe) | Where-Object { $_ -notlike 'ok|*' }) }
# $set: valori dello script dati, per esempio @{ vendita = '3' }
function Lab([string]$k, [string]$db = 'ks_pannello', [string]$acct = 'ks_prova', [string]$az = '', [hashtable]$set = @{}) {
    $s = (Get-Script $doc $k).Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = '$db';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = '$acct';")
    if ($az -ne '') { $s = $s.Replace('SET @ks_azienda_id = 0;', "SET @ks_azienda_id = $az;") }
    foreach ($n in $set.Keys) {
        $from = "SET @ks_$n = 'NON TOCCARE';"
        if (-not $s.Contains($from)) { throw ('voce assente nello script dati: ' + $n) }
        $s = $s.Replace($from, "SET @ks_$n = '" + $set[$n] + "';")
    }
    return $s
}
function Val([string]$sql) { return (((Invoke-PrivateSql $sql) -split "`n") | Select-Object -Skip 2 -First 1) }
function Snap { return ((Val "SELECT CONCAT((SELECT GROUP_CONCAT(COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE ORDER BY TABLE_NAME, ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE()), '|', (SELECT COUNT(*) FROM aziende_ecommerce));") + (Invoke-PrivateSql 'CHECKSUM TABLE aziende, aziende_ecommerce;')) }
function Rows { return (Val "SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', AziendeId, EcommerceAbilitato, COALESCE(ColoreAccento, '-'), COALESCE(VenditaA, '-'), PrezziSoloDopoAccesso, COALESCE(TestoPrezziNascosti, '-'), COALESCE(ListinoNuovaAzienda, '-'), COALESCE(IvaNuovaAzienda, '-'), COALESCE(OrdinaNuovaAzienda, '-')) ORDER BY AziendeId SEPARATOR ' '), '') FROM aziende_ecommerce;") }
$table = "CREATE TABLE aziende_ecommerce (id INT NOT NULL AUTO_INCREMENT, AziendeId INT NOT NULL, EcommerceAbilitato TINYINT(1) NOT NULL DEFAULT 0, DataCreazione DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, DataModifica DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, PRIMARY KEY (id), UNIQUE KEY UX_aziende_ecommerce_AziendeId (AziendeId)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci; INSERT INTO aziende_ecommerce (AziendeId, EcommerceAbilitato) VALUES (1, 1);"

try {
    # ---------------- (A)
    $exe = Build-Class $class 'base'
    $lines = @(& $exe)
    foreach ($l in $lines) { Check ($l -like 'ok|*') ('classe: ' + $l.Substring(3)) }
    Check ($lines.Count -eq 11) 'classe: tutti gli 11 casi eseguiti'

    # ---------------- (B) regole del testo
    foreach ($k in $names) {
        $s = Get-Script $doc $k
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        Check ($s -ne '' -and $s -notmatch '[^\x00-\x7F]' -and $code -notmatch '(?i)DEFINER|\bUSE\s|FOREIGN' -and $code -notmatch '(?im)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE)\s' -and $s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('script ' + $k + ': ASCII, parametri, nessuna scrittura diretta')
    }

    Start-PrivateMySql 'ks_pannello'
    $connection = 'Server=.;Protocol=pipe;Pipe Name=' + $script:PmPipe + ';Uid=ks_prova;Database=ks_pannello;SslMode=Disabled;AllowPublicKeyRetrieval=true'
    [IO.File]::WriteAllText($exe + '.config', '<?xml version="1.0"?><configuration><connectionStrings><add name="EntropicConnectionString" connectionString="' + $connection + '" /></connectionStrings></configuration>')
    function Site { return [string](& $exe 'vero') }
    [void](Invoke-PrivateSql "CREATE TABLE aziende (id INT NOT NULL, IvaTipo INT NOT NULL, RagioneSociale VARCHAR(100), URL1 VARCHAR(100), ListinoDefault INT, ListinoUser INT, CanOrder INT, PRIMARY KEY (id, IvaTipo)); INSERT INTO aziende VALUES (1,2,'Uno','a',1,1,1),(2,2,'Due','b',1,1,1),(3,1,'Tre','c',1,1,1),(3,2,'Tre','c',1,1,1); CREATE TABLE articoli_listini (id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, ArticoliId INT, NListino INT, Prezzo DOUBLE); INSERT INTO articoli_listini (ArticoliId, NListino, Prezzo) VALUES (1,6,10),(1,7,0);" -Write)
    Check ((Site) -eq '[|]') 'sito: tabella assente = nessun colore'
    Check (-not (Invoke-PrivateSql (Lab 'forward') -Write).Contains('FORWARD_OK')) 'forward senza tabella: STOP'
    $empty = '-:-:0:-:-:-:-'
    foreach ($start in @(5, 6)) {
        # da cinque colonne (mai eseguito 1A) e da sei (colore gia scelto): stesso arrivo, dati intatti
        [void](Invoke-PrivateSql ('DROP TABLE IF EXISTS aziende_ecommerce; ' + $table) -Write)
        $color = '-'
        if ($start -eq 6) { $color = '#1F5FA8'; [void](Invoke-PrivateSql "ALTER TABLE aziende_ecommerce ADD COLUMN ColoreAccento VARCHAR(7) NULL DEFAULT NULL; UPDATE aziende_ecommerce SET ColoreAccento = '#1F5FA8';" -Write) }
        $before = Snap
        $o = Invoke-PrivateSql (Lab 'preflight')
        Check ($o.Contains('PANNELLO_SITO_PREFLIGHT_OK') -and $o.Contains($(if ($start -eq 5) { 'sette colonne' } else { 'sei colonne' })) -and $before -eq (Snap)) ("da $start colonne: preflight OK, non scrive")
        foreach ($p in @(@('taikun', 'ks_prova', 'database'), @('ks_pannello', 'ks_taikun', 'account'))) {
            $o = Invoke-PrivateSql (Lab 'forward' $p[0] $p[1]) -Write
            Check ($o.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT') -and $before -eq (Snap)) ("da $start colonne: forward con " + $p[2] + ' sbagliato, nessuna scrittura')
        }
        $o = Invoke-PrivateSql (Lab 'forward') -Write
        Check ($o.Contains('PANNELLO_SITO_FORWARD_OK') -and (Rows) -eq ('1:1:' + $color + ':-:0:-:-:-:-')) ("da $start colonne: forward OK, riga intatta e niente di scelto")
        $after = Snap
        $o = Invoke-PrivateSql (Lab 'forward') -Write
        Check ($o.Contains('PANNELLO_SITO_FORWARD_OK') -and $after -eq (Snap)) ("da $start colonne: forward ripetuto, nessun cambio")
        Check ((Invoke-PrivateSql (Lab 'verify')).Contains('PANNELLO_SITO_VERIFY_OK')) ("da $start colonne: verify OK")
        Check ((Site) -eq ('[' + $color.Replace('-', '') + '|]')) ("da $start colonne: il sito legge il colore")
    }
    $old = [IO.File]::ReadAllText((Join-Path $root 'docs\AZIENDE_ECOMMERCE_DB_SCRIPTS.md'), $utf8) -replace "`r`n", "`n"
    $oldRollback = [regex]::Match($old, '(?s)## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_rollback\.sql\n\n```sql\n(.*?)```').Groups[1].Value.Replace("SET @ks_database_atteso = 'taikun';", "SET @ks_database_atteso = 'ks_pannello';").Replace("SET @ks_account_atteso = 'ks_taikun';", "SET @ks_account_atteso = 'ks_prova';")
    [void](Invoke-PrivateSql ("SET @KeepStoreConfirmEcommerceRollback = 1; SET @KeepStoreConfirmEcommerceRighe = 1;`n" + $oldRollback) -Write)
    Check ($oldRollback -ne '' -and $after -eq (Snap)) 'il vecchio rollback del 20/12, anche confermato, non cancella la tabella con le scelte'

    $row1 = '1:1:#1F5FA8:-:0:-:-:-:-'
    foreach ($b in @(@('0', @{ vendita = '3' }, 'azienda zero'), @('99', @{ vendita = '3' }, 'azienda inesistente'), @('3', @{ vendita = '3'; ecommerce = '1' }, 'azienda doppia'), @('1', @{}, 'niente da cambiare'),
            @('1', @{ vendita = '4' }, 'vendita fuori elenco'), @('1', @{ colore = 'rosso' }, 'colore non valido'), @('1', @{ iva_azienda = '0' }, 'IVA non valida'), @('1', @{ ordina_azienda = '2' }, 'ordina non valido'),
            @('1', @{ listino_azienda = '0' }, 'listino zero'), @('1', @{ listino_azienda = '7' }, 'listino senza prezzi'), @('1', @{ listino_azienda = '8' }, 'listino inesistente'), @('1', @{ prezzi_dopo_accesso = '' }, 'prezzi dopo accesso vuoto'),
            @('1', @{ testo_prezzi = ('x' * 201) }, 'testo troppo lungo'), @('2', @{ vendita = '3' }, 'riga nuova senza dire se ha il sito'))) {
        $o = Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' $b[0] $b[1]) -Write
        Check (-not $o.Contains('PANNELLO_SITO_DATI_OK') -and (Rows) -eq $row1) ('dati, ' + $b[2] + ': nessuna scrittura')
    }
    $o = Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' '1' @{ vendita = '3'; listino_azienda = '6'; iva_azienda = '1'; ordina_azienda = '0'; prezzi_dopo_accesso = '1'; testo_prezzi = 'Accedi per i prezzi' }) -Write
    Check ($o.Contains('PANNELLO_SITO_DATI_OK') -and (Rows) -eq '1:1:#1F5FA8:3:1:Accedi per i prezzi:6:1:0') 'dati: tutte le scelte scritte, colore non toccato'
    $o = Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' '1' @{ vendita = ''; colore = '#6b3a5e' }) -Write
    Check ($o.Contains('PANNELLO_SITO_DATI_OK') -and (Rows) -eq '1:1:#6B3A5E:-:1:Accedi per i prezzi:6:1:0') 'dati: una scelta tolta, le altre restano'
    $o = Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' '2' @{ vendita = '1'; ecommerce = '0' }) -Write
    Check ($o.Contains('PANNELLO_SITO_DATI_OK') -and (Rows) -like '* 2:0:-:1:0:-:-:-:-') 'dati: riga nuova per la seconda azienda'
    Check ((Site) -eq '[#6B3A5E|]') 'sito: ogni azienda il suo colore'
    [void](Invoke-PrivateSql 'UPDATE aziende_ecommerce SET VenditaA = 9 WHERE AziendeId = 2;' -Write)
    Check (-not (Invoke-PrivateSql (Lab 'verify')).Contains('VERIFY_OK')) 'verify: vede un valore non valido'
    $kept = Rows
    Check (-not (Invoke-PrivateSql ("SET @KeepStoreConfirmPannelloRollback = 1;`n" + (Lab 'rollback')) -Write).Contains('ROLLBACK_OK') -and (Rows) -eq $kept) 'rollback senza il numero delle righe: STOP'
    Check (-not (Invoke-PrivateSql ("SET @KeepStoreConfirmPannelloScelte = 2;`n" + (Lab 'rollback')) -Write).Contains('ROLLBACK_OK') -and (Rows) -eq $kept) 'rollback senza conferma: STOP'
    $rb = "SET @KeepStoreConfirmPannelloRollback = 1; SET @KeepStoreConfirmPannelloScelte = 2;`n"
    $o = Invoke-PrivateSql ($rb + (Lab 'rollback')) -Write
    Check ($o.Contains('PANNELLO_SITO_ROLLBACK_OK') -and (Site) -eq '[#6B3A5E|]' -and (Val "SELECT CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce'), '/', (SELECT COUNT(*) FROM aziende_ecommerce));") -eq '6/2') 'rollback: tolte solo le sei colonne, colore e righe restano'
    [void](Invoke-PrivateSql 'ALTER TABLE aziende_ecommerce ADD COLUMN VenditaA INT NULL;' -Write)
    $partial = Snap
    Check (-not (Invoke-PrivateSql (Lab 'forward') -Write).Contains('FORWARD_OK') -and -not (Invoke-PrivateSql (Lab 'verify')).Contains('VERIFY_OK') -and $partial -eq (Snap)) 'colonne a meta: forward e verify in STOP, nessun cambio'
    [void](Invoke-PrivateSql 'ALTER TABLE aziende_ecommerce DROP COLUMN VenditaA;' -Write)

    # ---------------- mutanti
    if (-not $SkipMutants -and $fails.Count -eq 0) {
        $n = 0
        foreach ($m in @(
            @('un solo deposito per tutti i database', 'Scopes.GetOrAdd(scopeKey,', 'Scopes.GetOrAdd("x",'),
            @('un errore toglie subito il colore', 'nowUtc - previous.GoodUtc <= KeepLastGood', 'False'),
            @('ultimo colore tenuto per sempre', 'nowUtc - previous.GoodUtc <= KeepLastGood', 'True'),
            @('ogni richiesta legge da sola', 'If current Is Nothing OrElse nowUtc >= current.NextUtc Then Volatile', 'If True Then Volatile'),
            @('scadenza ignorata', 'If snapshot Is Nothing OrElse nowUtc >= snapshot.NextUtc Then', 'If snapshot Is Nothing Then'))) {
            $n++
            if (-not $class.Contains($m[1])) { $fails.Add('mutazione non applicabile: ' + $m[0]); continue }
            $bad = @(Get-Bad (Build-Class ($class.Replace($m[1], $m[2])) ('m' + $n)))
            Check ($bad.Count -gt 0) ('mutazione presa: ' + $m[0])
        }
        $alter = [regex]::Match((Get-Script $doc 'forward'), "(?m)^SET @ks_s = IF\((.*?) AND @ks_pre = 1 AND @ks_stato = 6, 'ALTER").Groups[1].Value
        $before = Snap
        # il client si ferma al primo errore: la guardia dell'ALTER si prova togliendo anche il controllo in testa
        $noHead = [regex]::Replace((Lab 'forward' 'taikun'), "information_schema\.KEEPSTORE_STOP_[A-Z_]+", 'aziende')
        [void](Invoke-PrivateSql $noHead -Write)
        Check ($alter -ne '' -and $before -eq (Snap)) 'guardia dell''ALTER: tiene anche se i controlli in testa non fermano'
        [void](Invoke-PrivateSql ($noHead.Replace($alter + ' AND @ks_pre = 1 AND @ks_stato = 6', '@ks_stato = 6')) -Write)
        Check ($before -ne (Snap)) 'mutazione presa: ALTER senza guardia'
        [void](Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' '1' @{ vendita = '2' }) -Write)
        $loose = (Lab 'rollback').Replace('CAST(COALESCE(@KeepStoreConfirmPannelloScelte, -1) AS CHAR) = CAST(@ks_scelte AS CHAR)', '1 = 1')
        Check ((Invoke-PrivateSql ("SET @KeepStoreConfirmPannelloRollback = 1;`n" + $loose) -Write).Contains('ROLLBACK_OK')) 'mutazione presa: rollback senza il numero delle righe'
    }
    # ---------------- colonne aggiunte in coda da un altro gruppo (SITE-SALES-MODE-SCRIPT-COLUMNS-1A): l'ALTER vero del recesso online
    $withdrawal = [IO.File]::ReadAllText((Join-Path $root 'docs\RECESSO_DB_SCRIPTS.md'), $utf8)
    $tailAlter = [regex]::Match($withdrawal, "'(ALTER TABLE aziende_ecommerce ADD COLUMN RecessoAttivo.*?)', 'DO 0'\)").Groups[1].Value.Replace("''", "'")
    function Reset-Tail {
        [void](Invoke-PrivateSql ('DROP TABLE IF EXISTS aziende_ecommerce; ' + $table) -Write)
        [void](Invoke-PrivateSql (Lab 'forward') -Write)
        [void](Invoke-PrivateSql ($tailAlter + "; INSERT INTO aziende_ecommerce (AziendeId, EcommerceAbilitato, ColoreAccento, VenditaA, RecessoSpeseCliente, RecessoGiorniBanco) VALUES (2, 1, '#112233', 2, 1, 7); UPDATE aziende_ecommerce SET RecessoAttivo = 1, RecessoIndirizzo = 'Via Prova 1', RecessoEsclusioni = 'Su misura', RecessoGiorniBanco = 30 WHERE AziendeId = 1;") -Write)
    }
    function Tail { return (Val "SELECT GROUP_CONCAT(CONCAT_WS(':', AziendeId, RecessoAttivo, RecessoSpeseCliente, COALESCE(RecessoIndirizzo, '-'), COALESCE(RecessoEsclusioni, '-'), RecessoGiorniBanco) ORDER BY AziendeId SEPARATOR ' ') FROM aziende_ecommerce;") }
    $tail0 = '1:1:0:Via Prova 1:Su misura:30 2:0:1:-:-:7'
    Reset-Tail
    Check ($tailAlter -ne '' -and (Val "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce';") -eq '17' -and (Tail) -eq $tail0) 'recesso: tabella di prova con 17 colonne'
    $before = Snap
    Check ((Invoke-PrivateSql (Lab 'preflight')).Contains('PANNELLO_SITO_PREFLIGHT_OK')) 'recesso presente: preflight OK'
    Check ((Invoke-PrivateSql (Lab 'forward') -Write).Contains('PANNELLO_SITO_FORWARD_OK') -and $before -eq (Snap)) 'recesso presente: forward ripetuto OK, nessun cambio'
    Check ((Invoke-PrivateSql (Lab 'verify')).Contains('PANNELLO_SITO_VERIFY_OK')) 'recesso presente: verify OK'
    $tailRollback = "SET @KeepStoreConfirmPannelloRollback = 1; SET @KeepStoreConfirmPannelloScelte = 1;`n"
    $o = Invoke-PrivateSql ($tailRollback + (Lab 'rollback')) -Write
    Check (-not $o.Contains('ROLLBACK_OK') -and $before -eq (Snap)) 'recesso presente: rollback con le due conferme, STOP senza cambi'
    $o = Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' '1' @{ colore = '#1f5fa8' }) -Write
    Check ($o.Contains('PANNELLO_SITO_DATI_OK') -and (Rows) -like '1:1:#1F5FA8:*' -and (Tail) -eq $tail0) 'recesso presente: dati cambia il colore e non tocca il recesso'
    [void](Invoke-PrivateSql 'DELETE FROM aziende_ecommerce WHERE AziendeId = 2;' -Write)
    $o = Invoke-PrivateSql (Lab 'dati' 'ks_pannello' 'ks_prova' '2' @{ ecommerce = '1' }) -Write
    Check ($o.Contains('PANNELLO_SITO_DATI_OK') -and (Tail) -eq '1:1:0:Via Prova 1:Su misura:30 2:0:0:-:-:14') 'recesso presente: riga nuova con il recesso spento'
    if (-not $SkipMutants -and $fails.Count -eq 0) {
        $wide = '@ks_ncol >= 12 AND'; $strict = '@ks_ncol = 12 AND'
        $f = Lab 'forward'; $at = $f.LastIndexOf($wide)
        Check ($at -gt 0 -and -not (Invoke-PrivateSql ($f.Substring(0, $at) + $strict + $f.Substring($at + $wide.Length)) -Write).Contains('FORWARD_OK')) 'mutazione presa: forward, secondo controllo a 12 colonne esatte'
        $d = Lab 'dati' 'ks_pannello' 'ks_prova' '1' @{ colore = '#abcdef' }
        Check ($d.Contains($wide) -and -not (Invoke-PrivateSql ($d.Replace($wide, $strict)) -Write).Contains('DATI_OK')) 'mutazione presa: dati a 12 colonne esatte'
        Reset-Tail
        [void](Invoke-PrivateSql 'ALTER TABLE aziende_ecommerce MODIFY COLUMN VenditaA INT NULL DEFAULT NULL;' -Write)
        $v = Lab 'verify'
        Check (-not (Invoke-PrivateSql $v).Contains('VERIFY_OK') -and (Invoke-PrivateSql ($v.Replace(' AND @ks_nuove = 6', ''))).Contains('VERIFY_OK')) 'mutazione presa: sei colonne non controllate'
        Reset-Tail
        $before = Snap; $r = Lab 'rollback'
        [void](Invoke-PrivateSql ($tailRollback + $r.Replace($strict, $wide)) -Write)
        Check ($r.Contains($strict) -and $before -ne (Snap)) 'mutazione presa: rollback che accetta colonne in coda'
    }
} catch { $fails.Add('errore: ' + $_.Exception.Message); Write-Host ('  FAIL ' + $_.Exception.Message) }
finally {
    $s = Stop-PrivateMySql
    if ($s) { $fails.Add($s) }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fails.Count -gt 0) { Write-Host ('PANNELLO_SITO FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'PANNELLO_SITO PASS'
exit 0
