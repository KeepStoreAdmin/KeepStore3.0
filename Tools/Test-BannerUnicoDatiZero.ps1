[CmdletBinding()]
param([switch]$SkipLab)

# BANNER-UNICO-DATI-ZERO-1A. Tabella dei banner vuota su taikun per ripartire da zero (richiesta PO 21/12/2026).
# (A) blocchi conteggio, dati e verify in docs/BANNER_UNICO_DB_SCRIPTS.md: parametri, controllo esatto ripetuto in ogni DELETE,
#     conferma esplicita (parola e numero di banner uguale a quello attuale) azzerata dopo l'uso, click cancellati prima dei banner,
#     esito OK solo dai conteggi, niente ALTER, TRUNCATE, transazione, USE o DEFINER; mutanti.
# (B) LAB MySQL 8.4 con click sintetici delle due aziende e un click orfano: database o account sbagliato, conferma vuota,
#     in minuscolo, con spazio, numero sbagliato = nessuna riga tolta (client in --force); conferma giusta = 0 banner e 0 click;
#     rilancio dopo un banner nuovo = banner salvo; LAB rimesso identico (righe, click e AUTO_INCREMENT da SHOW CREATE TABLE).
# Solo ASCII (Windows PowerShell 5.1). Mai segreti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$docPath = Join-Path $root 'docs\BANNER_UNICO_DB_SCRIPTS.md'
$doc = [IO.File]::ReadAllText($docPath, $utf8)
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"
$stopDb = "'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'"
$noConf = "'SELECT ''CONFERMA_MANCANTE_NESSUNA_RIGA_CANCELLATA'' AS Esito'"
$delClick = 'SET @ks_s = IF(' + $guard + ", IF(@ks_ok = 1, 'DELETE FROM bannerv2_click WHERE BannerId > 0', " + $noConf + '), ' + $stopDb + ');'
$delBanner = 'SET @ks_s = IF(' + $guard + ", IF(@ks_ok = 1, 'DELETE FROM bannerv2 WHERE ID > 0', " + $noConf + '), ' + $stopDb + ');'
$okLine = "SET @ks_ok = IF(CAST(COALESCE(@KeepStoreConfirmBannerZero, '') AS BINARY) = CAST('CANCELLA_TUTTI_I_BANNER' AS BINARY) AND @KeepStoreBannerDaCancellare = (SELECT COUNT(*) FROM bannerv2), 1, 0);"
$esito = "SELECT IF((SELECT COUNT(*) FROM bannerv2) = 0 AND (SELECT COUNT(*) FROM bannerv2_click) = 0, 'BANNER_UNICO_DATI_ZERO_OK'"
$names = @('conteggio', 'dati', 'verify')
function Get-Script([string]$d, [string]$k) {
    $m = [regex]::Match($d, '(?s)## 20261221_BANNER_UNICO_DATI_ZERO_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if ($m.Success) { return ($m.Groups[1].Value -replace '\r\n', "`n") } else { return $null }
}
function Count-Of([string]$s, [string]$x) { return ([regex]::Matches($s, [regex]::Escape($x))).Count }

# ---------------------------------------------------------------- (A) statico
function Test-Static([string]$d) {
    $fails = New-Object Collections.Generic.List[string]
    function T([bool]$ok, [string]$n) { if (-not $ok) { $fails.Add($n) } }
    foreach ($k in $names) {
        $s = Get-Script $d $k
        T ($null -ne $s) ('Z01 blocco ' + $k)
        if ($null -eq $s) { continue }
        T ($s.Contains("SET @ks_database_atteso = 'taikun';") -and $s.Contains("SET @ks_account_atteso = 'ks_taikun';")) ('Z02 parametri ' + $k)
        T ($s.Contains($guard) -and $s.Contains('KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI')) ('Z03 controllo esatto ' + $k)
        $code = (@($s -split "`n" | Where-Object { -not $_.TrimStart().StartsWith('--') }) -join "`n")
        T (-not ($code -match '(?i)DEFINER|(^|\n)\s*USE\s|TRUNCATE|ALTER\s+TABLE|START\s+TRANSACTION|COMMIT|ROLLBACK|AUTO_INCREMENT')) ('Z04 niente DEFINER, USE, TRUNCATE, ALTER, transazione ' + $k)
        T (-not ($s -match '[^\x00-\x7F]')) ('Z05 solo ASCII ' + $k)
        foreach ($line in ($code -split "`n")) {
            if ($line -match '(?i)^\s*(CREATE|DROP|INSERT|UPDATE|DELETE|ALTER|RENAME|TRUNCATE|REPLACE|CALL)\s') { $fails.Add('Z06 scrittura fuori da PREPARE ' + $k) }
        }
        if ($k -ne 'dati') { T ((Count-Of $s "'DELETE FROM") -eq 0 -and -not $s.Contains('READ WRITE')) ('Z07 sola lettura ' + $k) }
    }
    $z = Get-Script $d 'dati'
    if ($null -ne $z) {
        T ((Count-Of $z "'DELETE FROM") -eq 2 -and (Count-Of $z $delClick) -eq 1 -and (Count-Of $z $delBanner) -eq 1) 'Z08 due DELETE, ognuno col controllo di database e account e con la conferma'
        T ($z.IndexOf($delClick) -ge 0 -and $z.IndexOf($delBanner) -gt $z.IndexOf($delClick)) 'Z09 click cancellati prima dei banner'
        $iC = $z.IndexOf("SET @KeepStoreConfirmBannerZero = '';"); $iN = $z.IndexOf('SET @KeepStoreBannerDaCancellare = 0;'); $iOk = $z.IndexOf($okLine)
        T ($iC -ge 0 -and $iN -ge 0 -and $iOk -gt $iC -and $iOk -gt $iN -and $iOk -lt $z.IndexOf($delClick)) 'Z10 conferma vuota (parola) e 0 (numero) nel testo, letta prima dei DELETE (parola esatta e numero di banner attuale)'
        $iDel = $z.IndexOf($delBanner)
        T ($iDel -ge 0 -and $z.IndexOf('SET @KeepStoreConfirmBannerZero = NULL;', $iDel) -gt $iDel -and $z.IndexOf('SET @KeepStoreBannerDaCancellare = NULL;', $iDel) -gt $iDel -and $z.IndexOf('SET @ks_ok = NULL;', $iDel) -gt $iDel) 'Z11 conferma azzerata dopo l uso'
        T ($z.Contains($esito)) 'Z12 esito OK solo dai conteggi reali'
    }
    $c = Get-Script $d 'conteggio'
    if ($null -ne $c) {
        T ($c.Contains('AS BannerDaCancellare') -and $c.Contains('LEFT JOIN aziende a ON a.id = b.AziendeId') -and $c.Contains('AS AziendaSconosciuta') -and $c.Contains('AS ClickDaCancellare') -and $c.Contains("'DELETE'")) 'Z13 conteggio per azienda, aziende sconosciute, click e privilegio DELETE'
    }
    $v = Get-Script $d 'verify'
    if ($null -ne $v) {
        T ($v.Contains("'BANNER_UNICO_DATI_ZERO_VERIFY_OK'") -and $v.Contains('(SELECT COUNT(*) FROM bannerv2) = 0') -and $v.Contains('(SELECT COUNT(*) FROM bannerv2_click) = 0') -and $v.Contains("TABLE_NAME IN ('vbannersito', 'vbannersitoclick')") -and $v.Contains("ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick')")) 'Z14 verify: zero righe, viste e routine presenti'
    }
    return $fails
}

$fails = @(Test-Static $doc)
if ($fails.Count -gt 0) { Write-Host 'BANNER_UNICO_DATI_ZERO FAIL (statico):'; $fails | ForEach-Object { Write-Host ('  ' + $_) }; exit 1 }
$mutants = @(
    @{ Id = 'M01 DELETE dei click tolto'; Old = "'DELETE FROM bannerv2_click WHERE BannerId > 0'"; New = "'SELECT 1'" },
    @{ Id = 'M02 DELETE dei banner senza controllo di database e account'; Old = $delBanner; New = $delBanner.Replace($guard, '1 = 1') },
    @{ Id = 'M03 DELETE dei banner senza conferma'; Old = "IF(@ks_ok = 1, 'DELETE FROM bannerv2 WHERE"; New = "IF(1 = 1, 'DELETE FROM bannerv2 WHERE" },
    @{ Id = 'M04 conferma non azzerata'; Old = "SET @KeepStoreConfirmBannerZero = NULL;"; New = '' },
    @{ Id = 'M05 esito OK senza conteggio'; Old = "IF((SELECT COUNT(*) FROM bannerv2) = 0 AND (SELECT COUNT(*) FROM bannerv2_click) = 0, 'BANNER_UNICO_DATI_ZERO_OK'"; New = "IF(1 = 1, 'BANNER_UNICO_DATI_ZERO_OK'" },
    @{ Id = 'M06 conferma senza il numero di banner'; Old = ' AND @KeepStoreBannerDaCancellare = (SELECT COUNT(*) FROM bannerv2)'; New = '' }
)
$survived = @()
foreach ($mu in $mutants) {
    if (-not $doc.Contains($mu.Old)) { $survived += ($mu.Id + ' (testo non trovato)'); continue }
    if (@(Test-Static ($doc.Replace($mu.Old, $mu.New))).Count -eq 0) { $survived += $mu.Id }
}
if ($survived.Count -gt 0) { Write-Host ('BANNER_UNICO_DATI_ZERO FAIL: mutanti sopravvissuti: ' + ($survived -join '; ')); exit 1 }
Write-Host ('  ok   statico e ' + $mutants.Count + ' mutanti rossi')
if ($SkipLab) { Write-Host 'BANNER_UNICO_DATI_ZERO_PASS static'; exit 0 }

# ---------------------------------------------------------------- (B) LAB
$labSql = Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'
$tmp = Join-Path $env:TEMP ('ks-bannerzero-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$labFails = New-Object Collections.Generic.List[string]
function Check([bool]$ok, [string]$name) { if ($ok) { Write-Host ('  ok   ' + $name) } else { Write-Host ('  FAIL ' + $name); $labFails.Add($name) } }
function Invoke-Sql([string]$sql, [switch]$Write, [switch]$Force) {
    $f = Join-Path $tmp ('q' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    try {
        $a = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $labSql, '-SqlFile', $f, '-MaxChars', '200000')
        if ($Write) { $a += '-Write' }
        if ($Force) { $a += '-Force' }
        return (@(& powershell.exe @a) -join "`n")
    } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
function Get-Value([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) { if ($lines[$i].Trim() -eq $label) { return $lines[$i + 1].Trim() } }
    return ''
}
function Get-Col([string]$out, [string]$label) {
    $lines = $out -split "`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) {
        $h = @($lines[$i].TrimEnd("`r") -split "`t"); $j = [array]::IndexOf($h, $label)
        if ($j -ge 0) { $v = @($lines[$i + 1].TrimEnd("`r") -split "`t"); if ($j -lt $v.Count) { return $v[$j].Trim() } }
    }
    return ''
}
$labDb = 'keepstore_regorder_lab_20261025'
function Lab-Script([string]$k, [string]$db, [string]$acct, [string]$word, [string]$number) {
    $s = Get-Script $doc $k
    $s = [regex]::Replace($s, "(?m)^SET @ks_database_atteso = 'taikun';$", "SET @ks_database_atteso = '" + $db + "';")
    $s = [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = '" + $acct + "';")
    if ($word -ne '') { $s = $s.Replace("SET @KeepStoreConfirmBannerZero = '';", "SET @KeepStoreConfirmBannerZero = '" + $word + "';") }
    if ($number -ne '') { $s = $s.Replace('SET @KeepStoreBannerDaCancellare = 0;', 'SET @KeepStoreBannerDaCancellare = ' + $number + ';') }
    return $s
}
$ident = Invoke-Sql "SELECT CONCAT(@@server_uuid, '|', DATABASE(), '|', SUBSTRING_INDEX(VERSION(), '.', 2)) AS ksval;"
if ((Get-Value $ident 'ksval') -ne ('1167ebae-d0c0-11f1-b348-9c7bef540c10|' + $labDb + '|8.4')) { Write-Host 'BANNER_UNICO_DATI_ZERO STOP: LAB non riconosciuto o non 8.4'; exit 1 }
$stateSql = @"
SET SESSION group_concat_max_len = 1000000;
SELECT CONCAT((SELECT COUNT(*) FROM bannerv2), '|',
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', ID, COALESCE(AziendeId, 'N'), COALESCE(Posizione, 'N'), COALESCE(Ordinamento, 'N'), COALESCE(Descrizione, 'N'), COALESCE(Immagine, 'N'), COALESCE(Link, 'N'), COALESCE(Target, 'N'), COALESCE(Abilitato, 'N'), COALESCE(DataInizio, 'N'), COALESCE(DataFine, 'N'), COALESCE(Sottotitolo, 'N'), COALESCE(TestoPulsante, 'N')) ORDER BY ID SEPARATOR ';')), '-') FROM bannerv2), '|',
  (SELECT COUNT(*) FROM bannerv2_click), '|',
  (SELECT COALESCE(MD5(GROUP_CONCAT(CONCAT_WS(',', BannerId, Giorno, Click) ORDER BY BannerId, Giorno SEPARATOR ';')), '-') FROM bannerv2_click)) AS ksval;
"@
function Get-State { return (Get-Value (Invoke-Sql $stateSql) 'ksval') }
function Get-AutoInc { $m = [regex]::Match((Invoke-Sql 'SHOW CREATE TABLE bannerv2;'), 'AUTO_INCREMENT=(\d+)'); if ($m.Success) { return [int64]$m.Groups[1].Value } else { return [int64]0 } }
function Get-Copies { return (Get-Value (Invoke-Sql "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'ks\_zz\_prova\_bz\_%';") 'ksval') }

if ((Get-Copies) -ne '0') { Write-Host 'BANNER_UNICO_DATI_ZERO STOP: copie di una prova precedente presenti (ks_zz_prova_bz_*)'; exit 1 }
$pristine = Get-State
$autoInc = Get-AutoInc
$nBanner = [int]($pristine.Split('|')[0])
if ($nBanner -lt 2 -or $autoInc -le 0) { Write-Host 'BANNER_UNICO_DATI_ZERO STOP: LAB senza banner o AUTO_INCREMENT non letto'; exit 1 }
[void](Invoke-Sql "CREATE TABLE ks_zz_prova_bz_banner LIKE bannerv2; INSERT INTO ks_zz_prova_bz_banner SELECT * FROM bannerv2; CREATE TABLE ks_zz_prova_bz_click LIKE bannerv2_click; INSERT INTO ks_zz_prova_bz_click SELECT * FROM bannerv2_click; SELECT 'ok' AS ksval;" -Write)
try {
    [void](Invoke-Sql "INSERT INTO bannerv2_click (BannerId, Giorno, Click) SELECT MIN(ID), CURDATE() - INTERVAL 40 DAY, 3 FROM bannerv2 WHERE AziendeId = 1 UNION ALL SELECT MIN(ID), CURDATE(), 2 FROM bannerv2 WHERE AziendeId = 2 UNION ALL SELECT 999999, CURDATE(), 1; SELECT 'ok' AS ksval;" -Write)
    $withClicks = Get-State
    Check ($withClicks.Split('|')[2] -eq ([string]([int]$pristine.Split('|')[2] + 3))) 'L00 click sintetici delle due aziende e un click orfano'
    $o = Invoke-Sql (Lab-Script 'conteggio' $labDb 'ks_claude_lab' $null $null)
    Check ((Get-Col $o 'BannerDaCancellare') -eq [string]$nBanner -and (Get-Col $o 'AziendaSconosciuta') -eq '0' -and (Get-Col $o 'ClickDaCancellare') -eq $withClicks.Split('|')[2] -and $withClicks -eq (Get-State)) 'L01 conteggio: numero di banner e di click, nessuna scrittura'
    $cases = @(
        @{ Id = 'L02 database sbagliato'; Db = 'taikun'; Acct = 'ks_claude_lab'; Word = 'CANCELLA_TUTTI_I_BANNER'; Num = [string]$nBanner },
        @{ Id = 'L03 account sbagliato'; Db = $labDb; Acct = 'ks_taikun'; Word = 'CANCELLA_TUTTI_I_BANNER'; Num = [string]$nBanner },
        @{ Id = 'L04 conferma vuota'; Db = $labDb; Acct = 'ks_claude_lab'; Word = $null; Num = [string]$nBanner },
        @{ Id = 'L05 conferma in minuscolo'; Db = $labDb; Acct = 'ks_claude_lab'; Word = 'cancella_tutti_i_banner'; Num = [string]$nBanner },
        @{ Id = 'L06 conferma con uno spazio'; Db = $labDb; Acct = 'ks_claude_lab'; Word = 'CANCELLA_TUTTI_I_BANNER '; Num = [string]$nBanner },
        @{ Id = 'L07 numero di banner sbagliato'; Db = $labDb; Acct = 'ks_claude_lab'; Word = 'CANCELLA_TUTTI_I_BANNER'; Num = [string]($nBanner + 1) },
        @{ Id = 'L08 numero non scritto'; Db = $labDb; Acct = 'ks_claude_lab'; Word = 'CANCELLA_TUTTI_I_BANNER'; Num = $null }
    )
    foreach ($c in $cases) {
        $o = Invoke-Sql (Lab-Script 'dati' $c.Db $c.Acct $c.Word $c.Num) -Write -Force
        Check ($withClicks -eq (Get-State) -and -not $o.Contains('BANNER_UNICO_DATI_ZERO_OK')) ($c.Id + ' (client in --force): nessuna riga tolta, nessun esito OK')
    }
    $o = Invoke-Sql ((Lab-Script 'dati' $labDb 'ks_claude_lab' 'CANCELLA_TUTTI_I_BANNER' ([string]$nBanner)) + "`nSELECT CONCAT(COALESCE(@KeepStoreConfirmBannerZero, 'NULL'), '|', COALESCE(@KeepStoreBannerDaCancellare, 'NULL'), '|', COALESCE(@ks_ok, 'NULL')) AS ksconf;") -Write
    $after = Get-State
    Check ($o.Contains('BANNER_UNICO_DATI_ZERO_OK') -and $after.StartsWith('0|-|0|-')) 'L09 conferma giusta: zero banner e zero click (anche orfani), esito OK'
    Check ((Get-Value $o 'ksconf') -eq 'NULL|NULL|NULL') 'L10 conferma azzerata dopo l uso'
    if ((Get-Value $o 'ksconf') -ne 'NULL|NULL|NULL') { Write-Host ('       ultime righe: ' + ((@($o -split "`n") | Select-Object -Last 6) -join ' / ')) }
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab' $null $null)
    Check ($o.Contains('BANNER_UNICO_DATI_ZERO_VERIFY_OK')) 'L11 verify OK'
    [void](Invoke-Sql "INSERT INTO bannerv2 (AziendeId, Posizione, Ordinamento, Descrizione, Immagine, Link, Target, Abilitato) VALUES (1, 3, 1, 'KSBZ banner nuovo', '', '', '_self', 1); SELECT 'ok' AS ksval;" -Write)
    $newState = Get-State
    $o = Invoke-Sql (Lab-Script 'dati' $labDb 'ks_claude_lab' 'CANCELLA_TUTTI_I_BANNER' ([string]$nBanner)) -Write -Force
    Check ($newState -eq (Get-State) -and $newState.StartsWith('1|') -and -not $o.Contains('BANNER_UNICO_DATI_ZERO_OK')) 'L12 rilancio con la stessa conferma dopo un banner nuovo: banner salvo'
    $o = Invoke-Sql (Lab-Script 'verify' $labDb 'ks_claude_lab' $null $null)
    Check (-not $o.Contains('BANNER_UNICO_DATI_ZERO_VERIFY_OK')) 'L13 verify con un banner presente: niente OK'
    $o = Invoke-Sql "SELECT COUNT(*) AS ksval FROM vbannersito WHERE Descrizione = 'KSBZ banner nuovo';"
    Check ((Get-Value $o 'ksval') -eq '1') 'L14 la vista vede il banner nuovo dopo lo svuotamento'
} finally {
    [void](Invoke-Sql ("DELETE FROM bannerv2_click; DELETE FROM bannerv2; INSERT INTO bannerv2 SELECT * FROM ks_zz_prova_bz_banner; INSERT INTO bannerv2_click SELECT * FROM ks_zz_prova_bz_click; ALTER TABLE bannerv2 AUTO_INCREMENT = " + $autoInc + "; DROP TABLE ks_zz_prova_bz_banner; DROP TABLE ks_zz_prova_bz_click; SELECT 'ok' AS ksval;") -Write)
}
Check ($pristine -eq (Get-State) -and $autoInc -eq (Get-AutoInc) -and (Get-Copies) -eq '0') 'L15 LAB rimesso identico (righe, click, AUTO_INCREMENT, nessuna copia)'
Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
if ($labFails.Count -gt 0) { Write-Host ('BANNER_UNICO_DATI_ZERO FAIL: ' + ($labFails -join '; ')); exit 1 }
Write-Host 'BANNER_UNICO_DATI_ZERO_PASS'
exit 0
