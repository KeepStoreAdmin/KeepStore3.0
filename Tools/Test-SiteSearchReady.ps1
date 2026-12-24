[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site', [int]$Phrases = 12)

# SITE-SEARCH-LEARNING-1A. Risultati pronti della ricerca (ks_ricerche_pronte) e registro compatto (ks_ricerche).
# (A) sorgenti: chiave con frase intera e listino, firma del catalogo, lettura con JSON_TABLE al posto delle espressioni testuali,
#     parte variabile del punteggio sempre dal vivo, calcolo con SELECT + un solo upsert, scritture solo da richieste ammesse, script DB standard.
# (B) funzioni pure compilate: chiave, lettura dell'elenco, programmi automatici, frasi registrabili.
# (C) sito LAB (https 127.0.0.1:18843, www.taikun.it azienda 1 e www.webaffare.it azienda 2): tabelle create con lo script forward del documento,
#     per frasi reali la pagina servita dal risultato pronto (seconda richiesta) e identica a quella di oggi (prima richiesta): articoli e ordine
#     della pagina 1 e 2, totale, filtri laterali, anche con un filtro marca; prova che il risultato pronto e davvero letto (riga alterata ->
#     ordine alterato); firma: titolo cambiato -> risultato pronto ignorato; registro una volta per sessione; programma automatico non registrato;
#     tabelle tolte col rollback -> pagina come oggi. Sito e database tornano come prima. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
$files = @{ page = Read-Repo 'articoli.aspx.vb'; ready = Read-Repo 'App_Code\KeepStoreSearchReady.vb'; doc = Read-Repo 'docs\SEARCH_READY_DB_SCRIPTS.md' }
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"

# ---------------------------------------------------------------- (A) sorgenti
function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fails = New-Object Collections.Generic.List[string]
    $p = [string]$f.page; $r = [string]$f.ready; $d = [string]$f.doc
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    # chiave: frase intera (userCerca) e listino, versione dell'algoritmo dentro la chiave
    T ($p -match 'KeepStoreSearchReady\.Key\(NListino, userCerca\)') 'S01 chiave = listino + frase intera'
    T ($r -match 'Sha256Hex\(AlgorithmVersion & "\|" & nListino\.ToString\(CultureInfo\.InvariantCulture\) & "\|" & If\(phrase, String\.Empty\)\)') 'S02 chiave con versione, listino e frase'
    # parte testuale separata dalla parte variabile; percorso di oggi con lo stesso SQL di prima
    T ($p -match 'Dim searchTextScoreSql As String = scoreBuilder\.ToString\(\) & "\)"') 'S03 punteggio testuale separato'
    T ($p -match 'scoreBuilder\.Append\(searchLiveScoreSql\)\.Append\("\)"\)') 'S04 punteggio completo = testo + parte variabile'
    T ($p -match '"\(ks_ready\.KsReadyText" & searchLiveScoreSql & "\) AS SearchScore') 'S05 risultato pronto: parte variabile dal vivo'
    foreach ($live in @('Giacenza', 'Export', 'InOfferta', 'Vetrina', 'visite')) {
        $m = [regex]::Match($p, '(?s)Dim searchLiveScoreSql As String =\s*(.*?)\r?\n\s*\r?\n')
        T ($m.Success -and $m.Groups[1].Value.Contains($live)) ('S06 parte variabile contiene ' + $live)
    }
    T ($p -match 'ks_ready\.KsReadyExact AS SearchExactId, ks_ready\.KsReadyTier AS SearchIdTier, ks_ready\.KsReadyCoverage AS SearchCoverage, ks_ready\.KsReadyHead AS SearchHeadRank') 'S07 chiavi della rilevanza dal risultato pronto'
    T ($p -match '" FROM vsuperarticoli " & If\(catalogReady IsNot Nothing, KeepStoreSearchReady\.ReadyJoinSql, String\.Empty\)') 'S08 JSON_TABLE solo con risultato pronto'
    T ($p -match '(?s)If catalogReady IsNot Nothing Then.{0,1400}searchWhereMain = String\.Empty') 'S09 WHERE testuale tolto solo con risultato pronto'
    T ($p -match '(?s)Else\s+searchWhereMain = BuildCatalogSearchWhere\(searchTokens\.Count\)') 'S10 WHERE testuale di oggi senza risultato pronto'
    T ($p -match 'catalogSearchIdsCache = If\(catalogReady\.Ids\.Count = 0, "NULL", String\.Join\(",", catalogReady\.Ids\)\)') 'S11 filtri laterali dagli stessi id'
    T ($p -match 'New System\.Web\.UI\.WebControls\.Parameter\("ksReady", TypeCode\.String, catalogReady\.Json\)') 'S12 elenco come parametro'
    # calcolo: stesse espressioni testuali, MAX per articolo, nessuna parte variabile
    $cm = [regex]::Match($p, '(?s)Dim computeSql As String =\s*(.*?)\r?\n\s*\r?\n')
    T ($cm.Success) 'S13 SQL del calcolo presente'
    if ($cm.Success) {
        $c = $cm.Groups[1].Value
        T ($c.Contains('searchTextScoreSql') -and $c.Contains('searchHeadSql') -and $c.Contains('searchWhereMain')) 'S14 calcolo con testo, chiavi e WHERE di oggi'
        T ($c -match 'MAX\(SearchExactId\), MAX\(SearchIdTier\), MAX\(SearchCoverage\), MAX\(SearchHeadRank\), MAX\(ks_text\)') 'S15 colonne nell ordine del JSON con MAX'
        T ($c -match 'GROUP BY id ORDER BY id') 'S16 una riga per articolo'
        T (-not $c.Contains('searchLiveScoreSql') -and -not $c.Contains('searchScoreSql')) 'S17 calcolo senza parte variabile'
    }
    T ($p -match 'KeepStoreSearchReady\.IsEligibleRequest\(HttpContext\.Current, IsPostBack\)') 'S18 scritture solo da richieste ammesse'
    T ($p -match '(?s)catalogSearchLogged.{0,600}Session\(') 'S19 registro una volta per sessione'
    T ($r -match '(?s)Private Shared Sub Compute\(.{0,200}Dim signature As String = ComputeSignature\(connectionString\).{0,900}cmd\.ExecuteReader\(\)') 'S20 firma letta prima della SELECT'
    T ($r -match 'ON DUPLICATE KEY UPDATE Firma=VALUES\(Firma\)') 'S21 un solo upsert'
    T (-not ($r -match '(?i)INSERT INTO ks_ricerche_pronte[^"]*SELECT')) 'S22 nessun INSERT...SELECT'
    T ($r -match 'If signature Is Nothing OrElse Not String\.Equals\(signature, storedSignature, StringComparison\.Ordinal\) Then Return Nothing') 'S23 firma diversa = nessun risultato pronto'
    T ($r -match 'If ids Is Nothing OrElse ids\.Count <> count Then Return Nothing') 'S24 elenco incompleto = nessun risultato pronto'
    T ($r -match 'mysql\.Number = 1146') 'S25 tabelle assenti = percorso di oggi'
    T ($r -match 'If count > MaximumArticles Then Return') 'S26 limite articoli nel calcolo'
    T ($r -match 'Dim text As String = SignatureText\(cmd\.ExecuteScalar\(\)\)' -and -not ($r -match 'Sha256Hex\(Convert\.ToString\(raw')) 'S30 firma letta come testo (non System.Byte[])'
    foreach ($t in @('articoli', 'marche', 'settori', 'categorie', 'tipologie', 'gruppi', 'sottogruppi', 'articoli_listini')) { T ($r -match ('FROM ' + $t + '\)')) ('S27 firma su ' + $t) }
    T ($r -match 'CRC32\(COALESCE\(DescrizioneLunga,''''\)\),CRC32\(COALESCE\(DescrizioneHTML,''''\)\)') 'S28 firma sui testi lunghi'
    T ($r -match 'p\.IndexOf\("@"c\) < 0') 'S29 niente frasi con @'
    # script del database: guardia, PREPARE per ogni scrittura, niente DEFINER, nomi ASCII
    foreach ($k in @('preflight', 'forward', 'verify', 'rollback')) {
        $mm = [regex]::Match($d, '(?s)## 20261217_SITE_SEARCH_LEARNING_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
        T ($mm.Success) ('D01 script ' + $k)
        if (-not $mm.Success) { continue }
        $s = $mm.Groups[1].Value
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('D02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('D03 guardia ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|\bUSE\s')) ('D04 niente DEFINER ne USE ' + $k)
        foreach ($line in ($s -split "`n")) {
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER)\s') { $fails.Add('D05 scrittura fuori da PREPARE ' + $k) }
            if ($line -match "^SET @ks_s = IF\(" -and $line -match '(?i)CREATE TABLE|DROP TABLE' -and -not $line.StartsWith('SET @ks_s = IF(' + $guard)) { $fails.Add('D06 scrittura senza guardia ' + $k) }
        }
        T (-not ($s -match '[^\x00-\x7F]')) ('D07 solo ASCII ' + $k)
    }
    if (-not $Quiet) { foreach ($x in $fails) { Write-Host ('  FAIL ' + $x) } }
    return ,$fails
}
$sourceFails = Test-Source $files
if ($sourceFails.Count -eq 0) { Write-Host '  ok   sorgenti e script del database' }
if (-not $SkipMutants -and $sourceFails.Count -eq 0) {
    $mutants = @(
        @{ Id = 'M01 chiave con le sole parole'; K = 'page'; Old = 'KeepStoreSearchReady.Key(NListino, userCerca)'; New = 'KeepStoreSearchReady.Key(NListino, String.Join(" ", searchTokens))' },
        @{ Id = 'M02 chiave senza listino'; K = 'ready'; Old = 'AlgorithmVersion & "|" & nListino.ToString(CultureInfo.InvariantCulture) & "|"'; New = 'AlgorithmVersion & "|"' },
        @{ Id = 'M03 firma ignorata'; K = 'ready'; Old = 'If signature Is Nothing OrElse Not String.Equals(signature, storedSignature, StringComparison.Ordinal) Then Return Nothing'; New = 'If signature Is Nothing Then Return Nothing' },
        @{ Id = 'M04 parte variabile congelata'; K = 'page'; Old = '"(ks_ready.KsReadyText" & searchLiveScoreSql & ") AS SearchScore'; New = '"(ks_ready.KsReadyText) AS SearchScore' },
        @{ Id = 'M05 registro senza sessione'; K = 'page'; Old = 'KeepStoreSearchReady.IsEligibleRequest(HttpContext.Current, IsPostBack)'; New = 'True' },
        @{ Id = 'M06 elenco incompleto accettato'; K = 'ready'; Old = 'If ids Is Nothing OrElse ids.Count <> count Then Return Nothing'; New = 'If ids Is Nothing Then Return Nothing' },
        @{ Id = 'M07 firma dopo la SELECT'; K = 'ready'; Old = 'Dim signature As String = ComputeSignature(connectionString)'; New = 'Dim signature As String = _signature' },
        @{ Id = 'M09 firma con Convert.ToString'; K = 'ready'; Old = 'Dim text As String = SignatureText(cmd.ExecuteScalar())'; New = 'Dim text As String = Convert.ToString(cmd.ExecuteScalar(), CultureInfo.InvariantCulture)' },
        @{ Id = 'M08 scrittura senza guardia'; K = 'doc'; Old = "SET @ks_s = IF(" + $guard + ", IF(@ks_ck_version = 1, 'CREATE TABLE IF NOT EXISTS ks_ricerche ("; New = "SET @ks_s = IF(1=1, IF(@ks_ck_version = 1, 'CREATE TABLE IF NOT EXISTS ks_ricerche (" }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        $copy = @{}; foreach ($k in $files.Keys) { $copy[$k] = $files[$k] }
        if (-not ([string]$copy[$mu.K]).Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
        $copy[$mu.K] = ([string]$copy[$mu.K]).Replace($mu.Old, $mu.New)
        if ((Test-Source $copy -Quiet).Count -eq 0) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('SEARCH_READY FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti dei sorgenti uccisi: ' + $mutants.Count)
}

# ---------------------------------------------------------------- (B) funzioni pure compilate (MySql.Data e System.Web dal Bin del sito)
function Test-Rules([string]$src) {
    $fails = New-Object Collections.Generic.List[string]
    $stub = "Public NotInheritable Class KeepStoreLog`r`n Public Shared Sub [Error](ByVal a As String, ByVal b As String, ByVal c As System.Exception, ByVal d As System.Web.HttpContext)`r`n End Sub`r`nEnd Class`r`nPublic NotInheritable Class HostingBackgroundQueue`r`n Public Sub Enqueue(ByVal work As System.Action)`r`n End Sub`r`nEnd Class"
    $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
    $opt = New-Object CodeDom.Compiler.CompilerParameters
    $opt.GenerateInMemory = $true
    foreach ($a in @('System.dll', 'System.Core.dll', 'System.Data.dll', 'System.Web.dll', 'System.Configuration.dll', 'Microsoft.VisualBasic.dll', (Join-Path $root 'Bin\MySql.Data.dll'))) { [void]$opt.ReferencedAssemblies.Add($a) }
    $res = $provider.CompileAssemblyFromSource($opt, [string[]]@($src, $stub)); $provider.Dispose()
    if ($res.Errors.HasErrors) { foreach ($e in $res.Errors) { if (-not $e.IsWarning) { $fails.Add('U00 compilazione: ' + $e.ErrorText) } }; return ,$fails }
    $t = $res.CompiledAssembly.GetType('KeepStoreSearchReady')
    $key = $t.GetMethod('Key'); $parse = $t.GetMethod('ParseIds'); $bot = $t.GetMethod('IsAutomatedAgent'); $loggable = $t.GetMethod('IsLoggablePhrase'); $lp = $t.GetMethod('LogPhrase')
    $k1 = $key.Invoke($null, [object[]]@(1, 'a30')); $k2 = $key.Invoke($null, [object[]]@(1, 'cerco a30')); $k3 = $key.Invoke($null, [object[]]@(10, 'a30')); $k4 = $key.Invoke($null, [object[]]@(1, 'A30'))
    if ($k1 -eq $k2) { $fails.Add('U01 a30 e cerco a30 con la stessa chiave') }
    if ($k1 -eq $k3) { $fails.Add('U02 listini diversi con la stessa chiave') }
    if ($k1 -eq $k4) { $fails.Add('U03 maiuscole diverse con la stessa chiave') }
    if ($k1 -notmatch '^[0-9a-f]{64}$') { $fails.Add('U04 chiave non esadecimale da 64') }
    $cases = @(
        @('U10 elenco valido', '[[12,1,1,2,0,8600000],[15,0,0,1,1,-3]]', '12,15'),
        @('U11 elenco vuoto', '[]', ''),
        @('U12 testo non JSON', 'abc', $null),
        @('U13 id zero', '[[0,1,1,1,1,1]]', $null),
        @('U14 parentesi aperta', '[[12,1,1,1,1,1]', $null),
        @('U15 tre livelli', '[[[12]]]', $null),
        @('U16 virgolette', '[["12",1]]', $null),
        @('U17 nullo', $null, $null)
    )
    foreach ($c in $cases) {
        $v = $parse.Invoke($null, [object[]]@(,$c[1]))
        $got = if ($null -eq $v) { $null } else { (@($v) -join ',') }
        if ($got -ne $c[2]) { $fails.Add($c[0] + ' = ' + $got) }
    }
    foreach ($ua in @('curl/8.4.0', 'Mozilla/5.0 (compatible; Googlebot/2.1)', '', 'python-requests/2.31', 'Mozilla/5.0 HeadlessChrome/120')) { if (-not $bot.Invoke($null, [object[]]@(,$ua))) { $fails.Add('U20 non riconosciuto: ' + $ua) } }
    if ($bot.Invoke($null, [object[]]@(,'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'))) { $fails.Add('U21 browser scambiato per programma') }
    if ($loggable.Invoke($null, [object[]]@(,'mario.rossi@example.com'))) { $fails.Add('U22 e-mail registrabile') }
    if (-not $loggable.Invoke($null, [object[]]@(,'603XL'))) { $fails.Add('U23 frase normale non registrabile') }
    if ($lp.Invoke($null, [object[]]@(,'  603XL ')) -cne '603xl') { $fails.Add('U24 frase del registro non normalizzata') }
    # firma: MySQL restituisce CONCAT_WS di numeri come byte; il testo deve essere i numeri, mai "System.Byte[]"
    $st = $t.GetMethod('SignatureText'); $okText = '11696:3526579124:1:2:3:4:5:6:128657:77'
    if ($st.Invoke($null, [object[]]@(,[Text.Encoding]::ASCII.GetBytes($okText))) -cne $okText) { $fails.Add('U30 firma in byte non letta') }
    if ($st.Invoke($null, [object[]]@(,$okText)) -cne $okText) { $fails.Add('U31 firma in testo non letta') }
    foreach ($bad in @('System.Byte[]', '1:2:3', '', '1:2:3:4:5:6:7:8:9:x', '1:2:3:4:5:6:7:8:9:')) { if ($null -ne $st.Invoke($null, [object[]]@(,$bad))) { $fails.Add('U32 firma non valida accettata: ' + $bad) } }
    if ($null -ne $st.Invoke($null, [object[]]@(,[DBNull]::Value))) { $fails.Add('U33 firma nulla accettata') }
    return ,$fails
}
$ruleFails = Test-Rules ([string]$files.ready)
foreach ($x in $ruleFails) { Write-Host ('  FAIL ' + $x) }
if ($ruleFails.Count -eq 0) { Write-Host '  ok   funzioni pure (chiave, elenco, programmi automatici, frasi)' }
$staticOk = ($sourceFails.Count -eq 0 -and $ruleFails.Count -eq 0)
if ($SkipLab) { if (-not $staticOk) { Write-Host 'SEARCH_READY FAIL'; exit 1 }; Write-Host 'SEARCH_READY PASS (senza sito LAB)'; exit 0 }
if (-not $staticOk) { Write-Host 'SEARCH_READY FAIL (sorgenti): LAB non eseguito'; exit 1 }

# ---------------------------------------------------------------- (C) sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$scripts = @{}
foreach ($k in @('forward', 'rollback')) {
    $mm = [regex]::Match([string]$files.doc, '(?s)## 20261217_SITE_SEARCH_LEARNING_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    $s = ($mm.Groups[1].Value -replace '\r\n', "`n")
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = 'keepstore_regorder_lab_20261025';")
    $scripts[$k] = [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = 'ks_claude_lab';")
}
$siteFiles = @('articoli.aspx.vb', 'App_Code\KeepStoreSearchReady.vb')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
$browserUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
function Get-Page([string]$hostName, [string]$path, [string]$jar, [string]$ua = $browserUa) {
    $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.html')
    $a = @('--noproxy', '*', '-s', '--max-time', '180', '--resolve', ($hostName + ':18843:127.0.0.1'), '-A', $ua, '-b', $jar, '-c', $jar, '-o', $out, '-w', '%{http_code}|%{remote_ip}|%{time_starttransfer}')
    $w = (& curl.exe @($a + ('https://' + $hostName + ':18843' + $path))) -join ''
    $parts = $w.Split('|')
    if ($parts.Count -lt 3 -or $parts[1] -ne '127.0.0.1') { throw ('NOT_LOOPBACK ' + $w) }
    $body = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
    return [pscustomobject]@{ Status = [int]$parts[0]; Seconds = [double]::Parse($parts[2], [Globalization.CultureInfo]::InvariantCulture); Body = $body }
}
# firma visibile della pagina: articoli in ordine, totale, filtri laterali con i conteggi
function Get-View([string]$html) {
    $ids = New-Object Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($html, 'data-ks-id="(\d+)"')) { if (-not $ids.Contains($m.Groups[1].Value)) { $ids.Add($m.Groups[1].Value) } }
    $tot = [regex]::Match($html, '(\d+) prodotti trovati').Groups[1].Value
    $fac = (@([regex]::Matches($html, "data-ks-batch-key=""(\w+)"" data-ks-batch-value='(\d+)'>\s*<span>([^<]*)</span>\s*<small>(\d+)</small>") | ForEach-Object { $_.Groups[1].Value + '=' + $_.Groups[2].Value + ':' + $_.Groups[4].Value }) -join ';')
    return ('ids=' + ($ids -join ',') + ' tot=' + $tot + ' fac=' + $fac)
}
function Sha([string]$s) { $h = [Security.Cryptography.SHA256]::Create(); try { return (-join ($h.ComputeHash($utf8.GetBytes($s)) | ForEach-Object { $_.ToString('x2') })) } finally { $h.Dispose() } }
function ReadyKey([int]$listino, [string]$phrase) { return (Sha ('search-ready-2|' + $listino + '|' + $phrase)) }
function Ready-Count([string]$key) { return (Get-Scalar ("SELECT COUNT(*) AS ksval FROM ks_ricerche_pronte WHERE Chiave='" + $key + "';")) }
function Wait-Ready([string]$key) { for ($i = 0; $i -lt 40; $i++) { if ((Ready-Count $key) -eq '1') { return $true }; Start-Sleep -Milliseconds 750 }; return $false }
function New-Jar([string]$hostName) { $j = Join-Path $tmp ('j' + [Guid]::NewGuid().ToString('N') + '.txt'); [void](Get-Page $hostName '/Default.aspx' $j); return $j }
$restoreArticle = $null; $originalHex = ''
function Restore-Article([string]$id, [string]$hex) {
    $value = if ($hex -eq 'NULL') { 'NULL' } elseif ($hex -match '^[0-9A-F]*$') { "CONVERT(UNHEX('" + $hex + "') USING utf8mb4)" } else { throw ('RESTORE_HEX ' + $id) }
    [void](Invoke-Sql ("UPDATE articoli SET Descrizione2 = " + $value + " WHERE id=" + $id + ";") -Write)
    Check ((Get-Scalar ("SELECT COALESCE(HEX(Descrizione2), 'NULL') AS ksval FROM articoli WHERE id=" + $id + ";")) -eq $hex) ('L13 titolo dell articolo ' + $id + ' ripristinato')
}
try {
    foreach ($f in $siteFiles) { [IO.File]::Copy((Join-Path $root $f), (Join-Path $SitePath $f), $true) }
    $o = (@(Invoke-Sql $scripts.forward -Write) | ForEach-Object { [string]$_ }) -join "`n"
    Check ($o -match 'SEARCH_READY_FORWARD_OK') 'L00 tabelle create con lo script forward'
    [void](Invoke-Sql 'DELETE FROM ks_ricerche_pronte; DELETE FROM ks_ricerche;' -Write)
    $warm = Get-Page 'www.taikun.it' '/Default.aspx' (Join-Path $tmp 'warm.txt')
    Check ($warm.Status -eq 200) 'L01 sito LAB raggiunto'
    # frasi reali del registro storico (dal 14/10/2026, senza @), piu due frasi di prova
    $raw = @(Invoke-Sql "SELECT LOWER(TRIM(QString)) AS q, COUNT(*) AS n FROM query_string WHERE Data >= '2026-10-14' AND QString NOT LIKE '%@%' AND QString NOT LIKE '%=%' GROUP BY LOWER(TRIM(QString)) ORDER BY n DESC LIMIT 40;")
    $list = New-Object Collections.Generic.List[string]
    foreach ($line in $raw) { $c = ([string]$line).Split("`t"); if ($c.Count -ge 2 -and $c[0] -ne 'q' -and $c[0] -match '^[a-z0-9 ]{2,40}$' -and $list.Count -lt $Phrases) { $list.Add($c[0]) } }
    foreach ($x in @('cartuccia hp', 'toner')) { if (-not $list.Contains($x)) { $list.Add($x) } }
    Check ($list.Count -ge 6) ('L02 frasi reali disponibili: ' + $list.Count)
    $cases = @()
    foreach ($ph in $list) { $cases += ,@('www.taikun.it', 1, $ph, '') }
    $cases += ,@('www.webaffare.it', 10, 'toner', ''); $cases += ,@('www.webaffare.it', 10, 'cartuccia hp', '')
    $cases += ,@('www.taikun.it', 1, 'toner', '&mr=31'); $cases += ,@('www.taikun.it', 1, 'toner', '&pg=2')
    $times = @{}
    foreach ($c in $cases) {
        $hostName = $c[0]; $listino = $c[1]; $ph = $c[2]; $extra = $c[3]
        $key = ReadyKey $listino $ph
        $q = '/articoli.aspx?q=' + [Uri]::EscapeDataString($ph) + $extra
        $jar = New-Jar $hostName
        $hadRow = ((Ready-Count $key) -eq '1')
        $a = Get-Page $hostName $q $jar
        $made = $hadRow -or (Wait-Ready $key)
        $b = Get-Page $hostName $q $jar
        $va = Get-View $a.Body; $vb = Get-View $b.Body
        Check ($a.Status -eq 200 -and $b.Status -eq 200 -and $made -and $va -eq $vb -and $va -match ' tot=\d') ('L03 identica con risultato pronto: ' + $hostName + ' ' + $ph + $extra + ' (' + [regex]::Match($va, ' tot=(\d*)').Groups[1].Value + ' articoli)')
        if (-not ($a.Status -eq 200 -and $b.Status -eq 200 -and $made)) { Write-Host ('       stato ' + $a.Status + '/' + $b.Status + ', riga pronta ' + $made + ', ' + $va.Substring(0, [Math]::Min(120, $va.Length))) }
        if ($va -ne $vb) { Write-Host ('       oggi:   ' + $va.Substring(0, [Math]::Min(300, $va.Length))); Write-Host ('       pronto: ' + $vb.Substring(0, [Math]::Min(300, $vb.Length))) }
        if ($ph -eq 'cartuccia hp' -and $hostName -eq 'www.taikun.it' -and $extra -eq '') { $times['oggi'] = $a.Seconds; $times['pronto'] = $b.Seconds }
    }
    # tempi: tre richieste per percorso (oggi = riga tolta prima di ogni richiesta, con interruttore spento dal registro)
    $key = ReadyKey 1 'cartuccia hp'; $jar = New-Jar 'www.taikun.it'
    $ready = @(); for ($i = 0; $i -lt 3; $i++) { $ready += (Get-Page 'www.taikun.it' '/articoli.aspx?q=cartuccia%20hp' $jar).Seconds }
    $today = @(); for ($i = 0; $i -lt 3; $i++) { [void](Invoke-Sql ("DELETE FROM ks_ricerche_pronte WHERE Chiave='" + $key + "';") -Write); $today += (Get-Page 'www.taikun.it' '/articoli.aspx?q=cartuccia%20hp' (New-Jar 'www.taikun.it') -ua 'curl/8').Seconds }
    $med = { param($v) $s = @($v | Sort-Object); $s[[int][Math]::Floor($s.Count / 2)] }
    Write-Host ('       tempi cartuccia hp (TTFB mediano): oggi ' + (& $med $today) + ' s, risultato pronto ' + (& $med $ready) + ' s')
    Check ((& $med $ready) -lt (& $med $today)) 'L04 risultato pronto piu veloce'
    # prova che la riga e letta: alzo il punteggio testuale dell'ultimo articolo, deve salire in cima
    $jar = New-Jar 'www.taikun.it'
    $base = Get-Page 'www.taikun.it' '/articoli.aspx?q=toner' $jar
    $keyT = ReadyKey 1 'toner'; [void](Wait-Ready $keyT)
    $lastId = Get-Scalar ("SELECT JSON_EXTRACT(Risultati, '$[last][0]') AS ksval FROM ks_ricerche_pronte WHERE Chiave='" + $keyT + "';")
    [void](Invoke-Sql ("UPDATE ks_ricerche_pronte SET Risultati = REPLACE(JSON_SET(Risultati, '$[last][1]', 1, '$[last][2]', 1, '$[last][3]', 99, '$[last][4]', 2, '$[last][5]', 99999999), ' ', '') WHERE Chiave='" + $keyT + "';") -Write)
    $bump = Get-Page 'www.taikun.it' '/articoli.aspx?q=toner' $jar
    $firstId = [regex]::Match($bump.Body, 'data-ks-id="(\d+)"').Groups[1].Value
    Check ($firstId -eq $lastId) ('L05 la pagina legge davvero il risultato pronto (articolo ' + $lastId + ' in cima)')
    # firma: un titolo cambiato rende la riga vecchia (entro 60 s): la pagina torna come oggi
    $originalHex = Get-Scalar ("SELECT COALESCE(HEX(Descrizione2), 'NULL') AS ksval FROM articoli WHERE id=" + $lastId + ";")
    $restoreArticle = $lastId
    [void](Invoke-Sql ("UPDATE articoli SET Descrizione2 = CONCAT(LEFT(COALESCE(Descrizione2,''), 250), ' ks') WHERE id=" + $lastId + ";") -Write)
    Start-Sleep -Seconds 62
    $after = Get-Page 'www.taikun.it' '/articoli.aspx?q=toner' $jar
    $firstAfter = [regex]::Match($after.Body, 'data-ks-id="(\d+)"').Groups[1].Value
    $firstBase = [regex]::Match($base.Body, 'data-ks-id="(\d+)"').Groups[1].Value
    Check ($firstAfter -eq $firstBase -and $firstAfter -ne $lastId) ('L06 catalogo cambiato: risultato pronto ignorato (primo ' + $firstAfter + ', atteso ' + $firstBase + ', alterato ' + $lastId + ')')
    Restore-Article $lastId $originalHex
    $restoreArticle = $null
    # registro: una volta per sessione e frase; un programma automatico non scrive
    [void](Invoke-Sql 'DELETE FROM ks_ricerche;' -Write)
    $j1 = New-Jar 'www.taikun.it'
    [void](Get-Page 'www.taikun.it' '/articoli.aspx?q=603XL' $j1); [void](Get-Page 'www.taikun.it' '/articoli.aspx?q=603xl&pg=2' $j1); [void](Get-Page 'www.taikun.it' '/articoli.aspx?q=603XL' $j1)
    $j2 = New-Jar 'www.taikun.it'; [void](Get-Page 'www.taikun.it' '/articoli.aspx?q=603xl' $j2)
    Start-Sleep -Seconds 3
    $cnt = Get-Scalar ("SELECT Conteggio AS ksval FROM ks_ricerche WHERE AziendeId=1 AND Chiave='" + (Sha '603xl') + "';")
    Check ($cnt -eq '2') ('L07 registro una volta per sessione: ' + $cnt)
    $res = Get-Scalar ("SELECT UltimiRisultati AS ksval FROM ks_ricerche WHERE AziendeId=1 AND Chiave='" + (Sha '603xl') + "';")
    Check ($res -match '^\d+$' -and [int]$res -ge 1) ('L08 registro con gli articoli trovati: ' + $res)
    $jb = Join-Path $tmp 'bot.txt'; [void](Get-Page 'www.taikun.it' '/Default.aspx' $jb 'curl/8'); [void](Get-Page 'www.taikun.it' '/articoli.aspx?q=stampante%20laser' $jb 'curl/8')
    Start-Sleep -Seconds 2
    Check ((Get-Scalar "SELECT COUNT(*) AS ksval FROM ks_ricerche WHERE Frase='stampante laser';") -eq '0') 'L09 programma automatico non registrato'
    $je = New-Jar 'www.taikun.it'; [void](Get-Page 'www.taikun.it' '/articoli.aspx?q=mario%40example.com' $je)
    Start-Sleep -Seconds 2
    Check ((Get-Scalar "SELECT COUNT(*) AS ksval FROM ks_ricerche WHERE Frase LIKE '%@%';") -eq '0') 'L10 nessuna frase con @'
    # rollback: tabelle tolte, la pagina resta come oggi
    $o = (@(Invoke-Sql ("SET @KeepStoreConfirmDropSearchReady = 1;`n" + $scripts.rollback) -Write) | ForEach-Object { [string]$_ }) -join "`n"
    Check ($o -match 'SEARCH_READY_ROLLBACK_OK') 'L11 rollback dello script'
    $jr = New-Jar 'www.taikun.it'
    $r1 = Get-Page 'www.taikun.it' '/articoli.aspx?q=toner' $jr
    Check ($r1.Status -eq 200 -and (Get-View $r1.Body) -eq (Get-View $base.Body)) 'L12 senza tabelle: pagina come oggi'
} finally {
    if ($null -ne $restoreArticle) { Restore-Article $restoreArticle $originalHex }
    [void](Invoke-Sql "DROP TABLE IF EXISTS ks_ricerche_pronte; DROP TABLE IF EXISTS ks_ricerche;" -Write)
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -eq $original[$f]) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue } else { [IO.File]::WriteAllBytes($p, $original[$f]) } }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('SEARCH_READY FAIL: ' + ($e2e -join ' | ')); exit 1 }
Write-Host 'SEARCH_READY PASS'
exit 0
