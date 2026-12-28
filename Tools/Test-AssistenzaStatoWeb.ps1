[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$ImageDir, [string]$GuardRoot, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# GESTIONALE-ASSISTENZA-4. Pagina web della riparazione (stato-riparazione.aspx?c=<codice>) e link corto (/r/?<codice>). (A) sorgenti con mutazioni; (B) sito LAB (https, 127.0.0.1:18843):
# mette gli script 1A, 3 e 4 dell'assistenza, una riparazione di prova "KSAT ...", controlla la pagina e rimette tutto com era.
# -ImageDir salva le immagini (telefono e computer). -GuardRoot: copia con cui confrontare il sito LAB (in un worktree le fini riga possono cambiare). Solo ASCII. Mai codici, segreti o nomi di clienti in output.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
$siteFiles = @('r\default.aspx', 'stato-riparazione.aspx', 'stato-riparazione.aspx.vb', 'App_Code\AssistenzaStatoWeb.vb', 'Public\assets\keepstore\css\stato-riparazione.css',
    'App_Code\KeepStoreContentSecurityPolicy.vb', 'App_Code\StorefrontCanonicalHostPolicy.vb', 'App_Code\StorefrontReturnUrlPolicy.vb', 'App_Code\KeepStoreAnalyticsGetModule.vb')
$src = @{}; foreach ($f in $siteFiles) { $src[$f] = Read-Repo $f }

# ---------------------------------------------------------------- (A) sorgenti
function Test-Source([hashtable]$f) {
    $r = New-Object Collections.Generic.List[string]
    $p = [string]$f['stato-riparazione.aspx']; $c = [string]$f['stato-riparazione.aspx.vb']; $a = [string]$f['App_Code\AssistenzaStatoWeb.vb']
    if ($p -match 'MasterPageFile' -or $p -match '<form' -or $p -notmatch 'EnableViewState="false"') { $r.Add('A1 pagina con master, modulo o ViewState') }
    if ($p -notmatch 'content="noindex, nofollow"' -or $p -match '(?i)og:|(src|href)=["'']https?:') { $r.Add('A2 indicizzabile o con risorse esterne') }
    if ($c -notmatch 'SetNoStore\(\)' -or $c -notmatch 'StorefrontSeoTenantContext\.Resolve\(Context\)' -or $c -notmatch 'tenant\.CompanyId, code\)') { $r.Add('A3 cache o azienda') }
    if ($a -notmatch 'CALL AssistenzaStatoWeb\(@azienda, @codice\)' -or ($a + $c) -match '(?i)\bSELECT\b.*\bFROM\b' -or ($a + $c) -match '(?i)Query(String)?\("?azienda') { $r.Add('A4 lettura fuori dalla routine') }
    if ([string]$f['App_Code\KeepStoreContentSecurityPolicy.vb'] -notmatch '"~/stato-riparazione\.aspx"') { $r.Add('A5 referrer con il codice') }
    if ([string]$f['App_Code\StorefrontCanonicalHostPolicy.vb'] -notmatch '"stato-riparazione\.aspx"') { $r.Add('A6 indicizzabile') }
    if ([string]$f['App_Code\StorefrontReturnUrlPolicy.vb'] -notmatch '"stato-riparazione\.aspx"') { $r.Add('A7 ritorno dopo l accesso') }
    if ([string]$f['App_Code\KeepStoreAnalyticsGetModule.vb'] -notmatch 'deny\.Add\("c"\)') { $r.Add('A8 codice nel registro') }
    if ([string]$f['r\default.aspx'] -notmatch 'ParseCode\(Request\.QueryString\.GetValues\(CType\(Nothing, String\)\)\)' -or [string]$f['r\default.aspx'] -notmatch 'noindex') { $r.Add('A9 link corto') }
    return ,$r
}
$bad = Test-Source $src
if ($bad.Count -gt 0) { $bad | ForEach-Object { Write-Host ('  FAIL ' + $_) }; exit 1 }
Write-Host '  ok   sorgenti'
if ($SkipLab) { Write-Host 'ASSISTENZA_STATO_WEB PASS (senza sito LAB)'; exit 0 }

# ---------------------------------------------------------------- (B) sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath -RepoRoot $(if ($GuardRoot) { $GuardRoot } else { $root }))) { Close-LabSite; exit 1 }
$labDb = 'keepstore_regorder_lab_20261025'
$docs = @{ '1' = (Read-Repo 'docs\ASSISTENZA_DB_SCRIPTS.md'); '3' = (Read-Repo 'docs\ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md'); '4' = (Read-Repo 'docs\ASSISTENZA_CONSEGNA_DB_SCRIPTS.md') }
$tags = @{ '1' = '20261226_ASSISTENZA_DB_1A_'; '3' = '20261227_ASSISTENZA_DB_3_'; '4' = '20261228_ASSISTENZA_DB_4_' }
$conf = @{ '1' = 'KeepStoreConfirmAssistenzaRollback'; '3' = 'KeepStoreConfirmAssistenzaLavoraRollback'; '4' = 'KeepStoreConfirmAssistenzaConsegnaRollback' }
function Lab-Script([string]$n, [string]$k) {
    $m = [regex]::Match($docs[$n], '(?s)## ' + $tags[$n] + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```'); if (-not $m.Success) { throw ('script non trovato ' + $n + $k) }
    $s = ($m.Groups[1].Value -replace '\r\n', "`n") -replace "(?m)^SET @ks_database_atteso = 'taikun';$", ("SET @ks_database_atteso = '" + $labDb + "';")
    return ($s -replace "(?m)^SET @ks_account_atteso = 'ks_taikun';$", "SET @ks_account_atteso = 'ks_claude_lab';")
}
function Sql([string]$q, [switch]$Write) { return ((@(Invoke-Sql $q -Write:$Write) | ForEach-Object { [string]$_ }) -join "`n") }
$tab = @('schedeinterventoin', 'schedelavorazione', 'schedainterventoin_varianti', 'schedadocumenti', 'schedeinterventoout', 'tokencollaboratori', 'schedatipobenevariante')
$inTab = "('" + ($tab -join "', '") + "')"
$auto = @{}
function Stato {
    $o = Sql ("SET SESSION information_schema_stats_expiry = 0;`nSELECT CONCAT('AI', TABLE_NAME, '=', COALESCE(AUTO_INCREMENT, 1)) AS v FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN $inTab ORDER BY TABLE_NAME;`nSELECT CONCAT('CO', COUNT(*)) AS v FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'schede%';`nSELECT CONCAT('RO', COUNT(*)) AS v FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE();`nCHECKSUM TABLE " + ($tab -join ', ') + ';')
    return ((@($o -split "`n") | Where-Object { $_ -match '^(AI|CO|RO)|^\S+\.\w+\t' }) -join '|')
}
function Pagina([string]$query) { return Invoke-Http ('/stato-riparazione.aspx' + $query) $jar }
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, (New-Object Text.UTF8Encoding($true))) }
$jar = Join-Path $tmp 'r.txt'
$nuovaR = $false; $prima = Stato; $fatti = New-Object Collections.Generic.List[string]
try {
    if ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'Assistenza%';") -ne '0') { throw 'le routine dell assistenza ci sono gia sul LAB: non le tocco' }
    $nuovaR = -not (Test-Path -LiteralPath (Join-Path $SitePath 'r')); if ($nuovaR) { [void][IO.Directory]::CreateDirectory((Join-Path $SitePath 'r')) }
    foreach ($f in $siteFiles) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), [IO.File]::ReadAllBytes((Join-Path $root $f))) }
    $az = Get-Scalar "SELECT id AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' ORDER BY id LIMIT 1;"
    $finto = 'ABCDEF0123'
    $r = Pagina ('?c=' + $finto)
    Check ($r.Status -eq 503 -and $r.Body -match 'Riprova fra poco' -and $r.Body -notmatch '(?i)mysql|PROCEDURE|exception') ('P01 database non ancora aggiornato: 503 con una frase chiara (stato ' + $r.Status + ')')
    foreach ($n in @('1', '3', '4')) { $fatti.Add($n); $o = Sql ((Lab-Script $n 'forward') + "`n" + (Lab-Script $n 'routine')) -Write; if ($o -notmatch '_ROUTINE_OK') { throw ('script ' + $n + ' non riuscito') } }
    $o = Sql ("INSERT INTO schedeinterventoin (AziendeId, DataIngresso, DataPrevista, Nominativo, Cellulare, Seriale1, InfoNote, Articolo, NumIntervento, AnnoIntervento, TipoBeneId, TipoAccordo, MaxSpesa) VALUES ($az, DATE_SUB(CURDATE(), INTERVAL 4 DAY), DATE_ADD(CURDATE(), INTERVAL 2 DAY), 'KSAT WEB', '3339999991', 'KSSEGRETO1', 'KSSEGRETO2', 'Prova <b>X1</b> & C', 57, 2026, (SELECT MIN(id) FROM schedatipobene), 1, 77.31);`nSET @a = LAST_INSERT_ID();`nCALL AssistenzaCodiceWeb(@a, $az, 0, @n);`n" +
        "INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, Motivazione, Costo, PerWeb) VALUES (@a, -1, DATE_SUB(NOW(), INTERVAL 4 DAY), NULL, 0, 0), (@a, 1, DATE_SUB(NOW(), INTERVAL 3 DAY), 'KSSEGRETO3', 77.32, 0), (@a, 1, DATE_SUB(NOW(), INTERVAL 2 DAY), 'Sostituito il vetro <script>alert(1)</script>', 0, 1), (@a, 2, DATE_SUB(NOW(), INTERVAL 1 DAY), 'La batteria arriva domani.', 0, 1);`n" +
        "INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo) VALUES (@a, -1, 'KSSEGRETO4', 1, 77.33, 2);`nSELECT 'ok' AS ksval;") -Write
    $cod = Get-Scalar "SELECT CodiceWeb AS ksval FROM schedeinterventoin WHERE Nominativo = 'KSAT WEB';"
    if ($cod.Length -ne 10) { throw 'riparazione di prova non creata' }
    $r = Pagina ('?c=' + $cod)
    Check ($r.Status -eq 200 -and $r.Body -match 'Riparazione n\.</span> 57/2026' -and $r.Body -match 'ks-rip-stato__nome">In attesa di un ricambio<' -and $r.Body -match 'La batteria arriva domani' -and $r.Body -match 'Prevista per il') ('P02 numero, stato, data prevista e nota (stato ' + $r.Status + ')')
    Check ($r.Body -match 'Sostituito il vetro &lt;script&gt;' -and $r.Body -match 'X1&lt;/b&gt; &amp; C' -and $r.Body -notmatch '<script') 'P03 testi del database codificati, nessuno script'
    Check ($r.Body -notmatch 'KSSEGRETO|KSAT|3339999991|77[.,]3' -and $r.Body -notmatch $cod) 'P04 mai importi, nome, telefono, seriale o note interne; il codice non e nella pagina'
    Check (([regex]::Matches($r.Body, 'ks-rip-passo"')).Count -eq 4 -and $r.Body.IndexOf('La batteria') -lt $r.Body.IndexOf('Sostituito il vetro')) 'P05 quattro passi, il piu recente in alto'
    Check ($r.Headers -match '(?im)^Cache-Control:.*no-store' -and $r.Headers -match '(?im)^X-Robots-Tag:.*noindex' -and $r.Headers -match '(?im)^Referrer-Policy: strict-origin\s*$' -and $r.Body -notmatch '(?i)gtag|fbq|consent') 'P06 niente memoria, motori di ricerca, codice nel referrer, pixel o banner'
    $r = Pagina ('?c=' + $cod.ToLowerInvariant().Replace('0', 'o').Replace('1', 'l')); Check ($r.Status -eq 200) 'P07 codice in minuscolo, o per zero, elle per uno: vale lo stesso'
    $null = Sql "INSERT INTO schedaimpostazioni (AziendeId, NomeComputer, Chiave, Valore) VALUES ($az, '', 'WhatsappNegozio', '333 123 4567'), ($az, '', 'EmailNegozio', 'prova@example.com');`nSELECT 1;" -Write
    $r = Pagina ('?c=' + $cod)
    Check ($r.Body -match 'href="https://wa\.me/393331234567\?text=[^"]*57%2F2026' -and $r.Body -match 'mailto:prova@example\.com') 'P13 WhatsApp ed e-mail delle impostazioni, col prefisso e il numero della riparazione'
    foreach ($q in @($cod, $cod.ToLowerInvariant(), ($cod + '&fbclid=x'))) { $r = Invoke-Http ('/r/?' + $q) $jar; Check ($r.Status -eq 302 -and $r.Headers -match ('(?im)^Location: \S*/stato-riparazione\.aspx\?c=' + $cod + '\s*$') -and $r.Headers -match '(?im)^X-Robots-Tag:.*noindex') ('P14 link corto (stato ' + $r.Status + ')') }
    $r = Invoke-Http ('/r?' + $cod) $jar; Check ($r.Status -eq 301 -and $r.Headers -match ('(?im)^Location: \S*/r/\?' + $cod + '\s*$')) ('P15 senza la barra: arriva lo stesso (stato ' + $r.Status + ')')
    $r = Invoke-Http '/r/?NONVALIDO' $jar; Check ($r.Status -eq 302 -and $r.Headers -match '(?im)^Location: \S*/stato-riparazione\.aspx\s*$') 'P16 link corto sbagliato: pagina non trovata, senza copiarlo'
    $corpi = @(); foreach ($q in @('', '?c=', ('?c=' + $finto), ('?c=' + $cod.Substring(0, 9)), ('?c=' + $cod + '&c=' + $cod), '?c=%27%20OR%201=1')) { $r = Pagina $q; $corpi += ([string]$r.Status + '|' + ($r.Body -match 'Riparazione non trovata')) }
    Check (@($corpi | Where-Object { $_ -ne '404|True' }).Count -eq 0) ('P08 senza codice, inventato, tagliato, ripetuto o strano: sempre lo stesso 404 (' + ($corpi -join ' ') + ')')
    $null = Sql "UPDATE schedeinterventoin SET AziendeId = $az + 1000 WHERE Nominativo = 'KSAT WEB';`nSELECT 1;" -Write
    $r = Pagina ('?c=' + $cod); Check ($r.Status -eq 404 -and $r.Body -notmatch '57/2026') ('P09 riparazione di un altra azienda: 404 (stato ' + $r.Status + ')')
    $null = Sql "UPDATE schedeinterventoin SET AziendeId = $az WHERE Nominativo = 'KSAT WEB';`nSELECT 1;" -Write
    if ($ImageDir) {
        . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
        $null = Sql "UPDATE schedeinterventoin SET Articolo = 'Modello di prova 128 GB' WHERE Nominativo = 'KSAT WEB';`nUPDATE schedelavorazione SET Motivazione = 'Sostituito il vetro.' WHERE Motivazione LIKE 'Sostituito il vetro%';`nSELECT 1;" -Write
        foreach ($v in @(@('telefono', 390, 844), @('stretto', 320, 700), @('medio', 360, 780), @('grande', 430, 932), @('computer', 1280, 900))) {
            $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width $v[1] -Height $v[2] -Mobile
            try {
                Open-KsUrl $b ($base + '/stato-riparazione.aspx?c=' + $cod)
                Check ([int](Invoke-KsJs $b 'document.documentElement.scrollWidth - window.innerWidth') -le 0) ('V' + $v[1] + ' la pagina sta tutta nello schermo')
                Save-KsScreenshot $b (Join-Path $ImageDir ('pagina-' + $v[0] + '.png')) -FullPage
                if ($v[0] -eq 'telefono') {
                    Open-KsUrl $b ($base + '/stato-riparazione.aspx?c=' + $finto); Save-KsScreenshot $b (Join-Path $ImageDir 'pagina-non-trovata.png') -FullPage
                }
            } finally { Stop-KsBrowser $b }
        }
    }
    $uscita = "SELECT id INTO @a FROM schedeinterventoin WHERE Nominativo = 'KSAT WEB';`nDELETE FROM schedeinterventoout WHERE SchedaId = @a;`nINSERT INTO schedeinterventoout (SchedaId, DataConsegna, Esito, GiorniGaranzia) VALUES (@a, DATE_SUB(CURDATE(), INTERVAL {0} DAY), 1, 15);`nSELECT 1;"
    $null = Sql ($uscita -f '2') -Write
    $r = Pagina ('?c=' + $cod)
    Check ($r.Status -eq 200 -and $r.Body -match 'ks-rip-stato__nome">Consegnata<' -and $r.Body -match 'Garanzia fino al' -and $r.Body -notmatch 'Prevista per il') 'P10 consegnata: esito e garanzia, niente data prevista'
    if ($ImageDir) { $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile; try { Open-KsUrl $b ($base + '/stato-riparazione.aspx?c=' + $cod); Save-KsScreenshot $b (Join-Path $ImageDir 'pagina-consegnata.png') -FullPage } finally { Stop-KsBrowser $b } }
    $null = Sql ($uscita -f '91') -Write
    $r = Pagina ('?c=' + $cod); Check ($r.Status -eq 404 -and $r.Body -notmatch '57/2026') 'P11 dopo 90 giorni dalla consegna: 404'
    $null = Sql ($uscita -f '90') -Write
    $r = Pagina ('?c=' + $cod); Check ($r.Status -eq 200) 'P12 l ultimo giorno si vede ancora'
    if (-not $SkipMutants) {
        $a = $src['App_Code\AssistenzaStatoWeb.vb']; $m1 = 'HttpUtility.HtmlEncode(Convert.ToString(passo("Nota"), CultureInfo.InvariantCulture))'
        if ($a.IndexOf($m1) -lt 0) { throw 'mutazione non trovata' }
        $null = Sql "UPDATE schedelavorazione l JOIN schedeinterventoin s ON s.id = l.SchedaId SET l.Motivazione = 'KS<script>1</script>' WHERE s.Nominativo = 'KSAT WEB' AND l.StatoInterventoId = 2;`nSELECT 1;" -Write
        Put-Site 'App_Code\AssistenzaStatoWeb.vb' ($a.Replace($m1, 'Convert.ToString(passo("Nota"), CultureInfo.InvariantCulture)'))
        $r = Pagina ('?c=' + $cod); Check ($r.Body -match '<script') 'M01 mutazione "nota non codificata": il controllo P03 la scopre'
        $c = $src['stato-riparazione.aspx.vb']; Put-Site 'App_Code\AssistenzaStatoWeb.vb' $a
        Put-Site 'stato-riparazione.aspx.vb' ($c.Replace('tenant.CompanyId, code)', 'tenant.CompanyId + 1000, code)'))
        $r = Pagina ('?c=' + $cod); Check ($r.Status -eq 404) 'M02 mutazione "azienda sbagliata": il controllo P02 la scopre'
        $f2 = $src.Clone(); $f2['stato-riparazione.aspx'] = $f2['stato-riparazione.aspx'].Replace('<%@ Page ', '<%@ Page MasterPageFile="~/Page.master" ')
        Check ((Test-Source $f2).Count -gt 0) 'M03 mutazione "con il master": il controllo A1 la scopre'
    }
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    if ($nuovaR) { [IO.Directory]::Delete((Join-Path $SitePath 'r')) }
    if ($fatti.Count -gt 0) {
        $mie = "(SELECT id FROM (SELECT id FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %') ks)"
        $q = "DELETE FROM schedeinterventoout WHERE SchedaId IN $mie;`nDELETE FROM schedelavorazione WHERE SchedaId IN $mie;`nDELETE FROM schedadocumenti WHERE SchedaId IN $mie;`nDELETE FROM schedaimpostazioni WHERE NomeComputer = '' AND Chiave IN ('WhatsappNegozio', 'EmailNegozio');`nDELETE FROM schedeinterventoin WHERE Nominativo LIKE 'KSAT %';`n"
        $null = Sql ($q + 'SELECT 1;') -Write
        for ($i = $fatti.Count - 1; $i -ge 0; $i--) { $n = $fatti[$i]; $o = Sql ('SET @' + $conf[$n] + " = 1;`n" + (Lab-Script $n 'rollback')) -Write; Check ($o -match '_ROLLBACK_OK') ('R' + $n + ' rollback') }
        $q = ''; foreach ($m in [regex]::Matches($prima, 'AI(\w+)=(\d+)')) { $q += 'ALTER TABLE ' + $m.Groups[1].Value + ' AUTO_INCREMENT = ' + $m.Groups[2].Value + ";`n" }
        $null = Sql ($q + 'SELECT 1;') -Write
    }
    $dopo = Stato; Check ($prima -eq $dopo) 'Z01 LAB identico a prima'
    if ($prima -ne $dopo) { Write-Host $prima; Write-Host $dopo }
    Close-LabSite
}
if ($e2e.Count -gt 0) { Write-Host ('ASSISTENZA_STATO_WEB FAIL: ' + $e2e.Count); exit 1 }
Write-Host 'ASSISTENZA_STATO_WEB PASS'
exit 0
