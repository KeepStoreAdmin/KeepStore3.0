[CmdletBinding()]
param([switch]$SkipLab, [switch]$SkipMutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# VETRINA-INTERNA-TOTEM-1A. La vetrina per TV o totem (vetrina_interna.aspx, link del gestionale frmBollini con ?n=<listino>) mostrava a chiunque i
# prezzi di qualunque listino e, con la cultura it-IT ("12,99 €"), cifre del prezzo sbagliate. Decisioni del PO (02/12/2026): senza chiave solo il
# listino pubblico dell'azienda del sito; un altro listino solo con la chiave dell'azienda (?k=, tabella vetrina_interna_chiavi,
# docs/VETRINA_INTERNA_DB_SCRIPTS.md); altrimenti pagina vuota (404). (A) sorgenti, (B) funzioni pure compilate con casi limite e mutazioni,
# (C) sito LAB (https, 127.0.0.1:18843, host www.taikun.it): tabella creata con lo script forward del documento e tolta con il suo rollback,
# prezzi mostrati (centesimi ricostruiti dalle immagini) confrontati con il database, due mutazioni eseguite sul sito. La chiave non si stampa mai.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return [IO.File]::ReadAllText((Join-Path $root $rel), $utf8) }
$files = @{ page = Read-Repo 'vetrina_interna.aspx'; code = Read-Repo 'vetrina_interna.aspx.vb'; rules = Read-Repo 'App_Code\KeepStoreVetrinaInterna.vb'
    csp = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'; host = Read-Repo 'App_Code\StorefrontCanonicalHostPolicy.vb'; doc = Read-Repo 'docs\VETRINA_INTERNA_DB_SCRIPTS.md' }
# DB-SCRIPTS-ACCOUNT-GUARD-1A: controllo di database e account (confronto esatto) che ogni istruzione che scrive deve contenere
$guard = "CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"

# ---------------------------------------------------------------- (A) sorgenti
function Test-Source([hashtable]$f, [switch]$Quiet) {
    $fail = New-Object Collections.Generic.List[string]
    $p = [string]$f.page; $c = [string]$f.code
    if ($p -match 'QueryStringParameter' -or $p -notmatch '<asp:Parameter Name="NListino" Type="Int32" />') { $fail.Add('S1 listino ancora preso dall indirizzo') }
    if ($p -notmatch 'DataSourceID="SqlData_ArticoliVetrina" EnableViewState="false"') { $fail.Add('S1 Repeater con ViewState') }
    if ($c -notmatch 'Protected Sub Page_Load\([^)]*\) Handles Me\.Load' -or $c -notmatch 'StorefrontSeoTenantContext\.Resolve\(Context\)' -or $c -notmatch 'StorefrontCommercialIsolationPolicy\.ResolveAnonymousPriceList\(' -or $c -match 'Session\(') { $fail.Add('S2 listino non ricavato dall azienda del sito') }
    if ($c -notmatch '(?s)If allowedPriceListId <= 0 Then\s+Repeater1\.DataSourceID = String\.Empty\s+Repeater1\.Visible = False\s+Response\.StatusCode = 404') { $fail.Add('S3 rifiuto senza 404 o con il Repeater ancora legato') }
    if ($c -notmatch 'SelectParameters\("NListino"\)\.DefaultValue = allowedPriceListId\.ToString') { $fail.Add('S3 parametro non dal listino consentito') }
    if ($c -notmatch 'FROM vetrina_interna_chiavi WHERE AziendeId = @AziendeId' -or $c -notmatch 'Catch ex As MySqlException\s+Return Nothing') { $fail.Add('S4 chiave non letta dalla tabella dell azienda') }
    # S5 (VETRINA-INTERNA-REFRESH-1A) prezzo in testo con la regola dello sconto del sito; marca e titolo codificati; percorsi nuovi, nessuna risorsa esterna
    if ($c -notmatch 'Dim discount As Boolean = inOffer AndAlso baseCents > 0 AndAlso shownCents > 0 AndAlso\s+StorefrontPriceState\.ShowsDiscount\(baseCents / 100D, shownCents / 100D\)' -or $c -notmatch 'KeepStoreVetrinaInterna\.PriceText\(' -or $c -match 'Substring\(2\)' -or $p -notmatch '<asp:Literal ID="ltMarca" runat="server" Mode="Encode" />' -or $p -notmatch '<asp:Literal ID="ltTitolo" runat="server" Mode="Encode" />') { $fail.Add('S5 prezzo, sconto o codifica non come deciso') }
    if ($p -match '(?i)(src|href)=["'']?(https?:)?//' -or $p -match 'Images/vetrina_interna' -or $p -match 'Public/Bollini' -or $c -match 'Public/Bollini' -or $p -notmatch 'ThemeManager\.Asset\("css/vetrina-interna\.css"\)' -or $p -notmatch 'ThemeManager\.Asset\("js/vetrina-interna\.js"\)' -or $c -notmatch 'BollinoFolder As String = "/Public/assets/images/bollini/"') { $fail.Add('S5 risorse esterne o percorsi vecchi') }
    if ([string]$f.csp -notmatch '"~/vetrina_interna\.aspx"') { $fail.Add('S6 vetrina senza referrer ridotto (chiave nell indirizzo)') }
    if ([string]$f.host -notmatch '"vetrina_interna\.aspx"') { $fail.Add('S6 vetrina indicizzabile') }
    # S7 (DB-SCRIPTS-ACCOUNT-GUARD-1A) ogni blocco SQL: parametri taikun/ks_taikun, controllo in testa, nessuna scrittura fuori dal controllo
    $blocks = [regex]::Matches([string]$f.doc, '(?s)```sql\r?\n(.*?)```')
    if ($blocks.Count -ne 6) { $fail.Add('S7 blocchi SQL attesi 6, trovati ' + $blocks.Count) }
    foreach ($bl in $blocks) {
        $t = $bl.Groups[1].Value
        if ($t -notmatch "(?m)^SET @ks_database_atteso = 'taikun';\r?$" -or $t -notmatch "(?m)^SET @ks_account_atteso = 'ks_taikun';\r?$") { $fail.Add('S7 blocco senza i parametri taikun e ks_taikun') }
        $gateLine = 'SET @ks_s = IF(' + $guard + ", 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');"
        if ($t.IndexOf($gateLine, [StringComparison]::Ordinal) -lt 0) { $fail.Add('S7 blocco senza il controllo in testa') }
        if ($t -match '(?im)^\s*(CREATE|INSERT|UPDATE|DROP|ALTER|DELETE|REPLACE|TRUNCATE|RENAME)\b') { $fail.Add('S7 scrittura fuori dal controllo') }
        foreach ($ln in ($t -split "`n")) {
            if ($ln -match "(CREATE TABLE|INSERT INTO|UPDATE vetrina|DROP TABLE)" -and -not $ln.StartsWith('SET @ks_s = IF(' + $guard + ', ')) { $fail.Add('S7 scrittura senza il controllo completo: ' + $ln.Substring(0, [Math]::Min(60, $ln.Length))) }
        }
    }
    # S8 (VETRINA-INTERNA-DESIGN-1A) testata FUORI dalle schede (la prima scheda resta la prima figlia senza JavaScript), invito con il codice
    # codificato, versioni nuove di CSS e JS, versione del bollino dalla data del file, bollini di offerta solo con sconto, logo solo se il nome
    # e valido senza ripiego (SafeLogoFileName restituisce logo.svg per i nomi non validi) e il file esiste, colore dell'azienda.
    if ($p -notmatch '(?s)<header class="ks-vetrina-testata">.*?</header>\s*<div class="ks-vetrina" id="ksVetrina">\s*<asp:Repeater ID="Repeater1"') { $fail.Add('S8 testata non fuori dalle schede o schede non prime figlie') }
    if ($p -notmatch 'Chiedi informazioni al nostro personale' -or $p -notmatch '<asp:Literal ID="ltCodice" runat="server" Mode="PassThrough" />' -or $c -notmatch '"<p class=""ks-invito__codice"">Codice <strong>" & HttpUtility\.HtmlEncode\(codice\) & "</strong></p>"' -or $c -notmatch 'If\(codice\.Length = 0, String\.Empty,') { $fail.Add('S8 invito o codice non codificato') }
    if ($p -notmatch 'ThemeManager\.Asset\("css/vetrina-interna\.css"\) %>\?v=20261203d' -or $p -notmatch 'ThemeManager\.Asset\("js/vetrina-interna\.js"\) %>\?v=20261203d' -or $p -notmatch 'ThemeManager\.Asset\("css/tenant-accent\.css"\)' -or $p -notmatch 'data-ks-company="<%= CompanyAttribute %>"') { $fail.Add('S8 versioni di CSS e JS o colore dell azienda') }
    if ($c -notmatch '"\?v=" & IO\.File\.GetLastWriteTimeUtc\(bollinoPath\)\.Ticks\.ToString\(CultureInfo\.InvariantCulture\)') { $fail.Add('S8 bollino senza versione') }
    if ($c -notmatch 'If bollino IsNot Nothing AndAlso KeepStoreVetrinaInterna\.ShowsBollino\(bollino, discount\) Then') { $fail.Add('S8 bollino di offerta mostrato senza sconto') }
    if ($c -notmatch 'String\.Equals\(KeepStoreEmailLogo\.SafeLogoFileName\(logoName\), logoName, StringComparison\.Ordinal\) AndAlso IO\.File\.Exists\(Server\.MapPath\(KeepStoreEmailLogo\.BuildLogoPath\(logoName\)\)\)' -or $c -notmatch 'HttpUtility\.HtmlEncode\(tenant\.CompanyName\.Trim\(\)\)') { $fail.Add('S8 logo con ripiego o nome non codificato') }
    if (-not $Quiet) { foreach ($x in $fail) { Write-Host ('  FAIL ' + $x) } }
    return ($fail.Count -eq 0)
}
$sourceOk = Test-Source $files
# S9 (REPO-CLEANUP-VS-VETRINA-1A) indice di Git: i 4 bollini standard versionati nel percorso nuovo e immagini valide; nulla di versionato
# sotto le cartelle vecchie della vetrina e sotto .vs (percorsi della radice del repository, non il disco: i worktree in .claude ne hanno copie)
Add-Type -AssemblyName System.Drawing
$bollini = @('novita.png', 'offertaSpeciale.gif', 'sottocosto.jpg', 'superOfferta.png')
function Test-RepoAssets([string[]]$tracked) {
    $fail = New-Object Collections.Generic.List[string]
    foreach ($n in $bollini) {
        $rel = 'Public/assets/images/bollini/' + $n
        if ($tracked -notcontains $rel) { $fail.Add('S9 bollino non versionato nel percorso nuovo: ' + $n); continue }
        $bytes = [IO.File]::ReadAllBytes((Join-Path $root $rel))
        $png = $bytes.Length -gt 8 -and $bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47
        $gif = $bytes.Length -gt 6 -and $bytes[0] -eq 0x47 -and $bytes[1] -eq 0x49 -and $bytes[2] -eq 0x46 -and $bytes[3] -eq 0x38
        $jpg = $bytes.Length -gt 3 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8 -and $bytes[2] -eq 0xFF
        if (-not ($png -or $gif -or $jpg)) { $fail.Add('S9 bollino non e un immagine valida: ' + $n) }
        # VETRINA-INTERNA-DESIGN-1A: immagine decodificata davvero, 800x400, formato uguale all'estensione (nessuna impronta: i byte cambiano fra build di Windows)
        $want = @{ '.png' = [Drawing.Imaging.ImageFormat]::Png.Guid; '.gif' = [Drawing.Imaging.ImageFormat]::Gif.Guid; '.jpg' = [Drawing.Imaging.ImageFormat]::Jpeg.Guid }[[IO.Path]::GetExtension($n).ToLowerInvariant()]
        try {
            $ms = New-Object IO.MemoryStream(,$bytes); $img = [Drawing.Image]::FromStream($ms)
            try { if ($img.Width -ne 800 -or $img.Height -ne 400 -or $img.RawFormat.Guid -ne $want) { $fail.Add('S9 bollino non 800x400 o formato diverso dall estensione: ' + $n) } } finally { $img.Dispose(); $ms.Dispose() }
        } catch { $fail.Add('S9 bollino non decodificabile: ' + $n) }
    }
    foreach ($t in $tracked) { if ($t -match '^(Images/vetrina_interna/|Images/cifre_vetrina/|Public/Bollini/|\.vs/)') { $fail.Add('S9 file vecchio ancora versionato: ' + $t) } }
    return ,$fail
}
$tracked = @(& git -C $root ls-files -- 'Public/assets/images/bollini' 'Images/vetrina_interna' 'Images/cifre_vetrina' 'Public/Bollini' '.vs')
$repoFails = Test-RepoAssets $tracked
if ($repoFails.Count -gt 0) { foreach ($x in $repoFails) { Write-Host ('  FAIL ' + $x) }; $sourceOk = $false } else { Write-Host '  ok   repository: bollini nel percorso nuovo, nessun file vecchio' }
if (-not $SkipMutants -and $repoFails.Count -eq 0) {
    $repoMutants = @(
        @{ Id = 'MA1_BOLLINO_MANCANTE'; List = @($tracked | Where-Object { $_ -ne 'Public/assets/images/bollini/sottocosto.jpg' }) },
        @{ Id = 'MA2_VECCHIO_RIMESSO'; List = @($tracked + 'Public/Bollini/novita.png') },
        @{ Id = 'MA3_VS_RIMESSO'; List = @($tracked + '.vs/slnx.sqlite') }
    )
    $repoSurvived = @($repoMutants | Where-Object { (Test-RepoAssets ([string[]]$_.List)).Count -eq 0 } | ForEach-Object { $_.Id })
    if ($repoSurvived.Count -gt 0) { Write-Host ('VETRINA_INTERNA FAIL mutanti del repository sopravvissuti: ' + ($repoSurvived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti del repository uccisi: ' + $repoMutants.Count)
}
if ($sourceOk) { Write-Host '  ok   sorgenti' }
if (-not $SkipMutants -and $sourceOk) {
    $mutants = @(
        @{ Id = 'M1_QUERYSTRING'; File = 'page'; Old = '<asp:Parameter Name="NListino" Type="Int32" />'; New = '<asp:QueryStringParameter Name="NListino" QueryStringField="n" />' },
        @{ Id = 'M2_NO_404'; File = 'code'; Old = 'Response.StatusCode = 404'; New = 'Response.StatusCode = 200' },
        @{ Id = 'M3_BOUND'; File = 'code'; Old = 'Repeater1.DataSourceID = String.Empty'; New = 'Repeater1.Visible = True' },
        @{ Id = 'M5_GUARD_TRUE'; File = 'doc'; Old = ('SET @ks_s = IF(' + $guard + ', IF(@ks_ck_version'); New = 'SET @ks_s = IF(1 = 1, IF(@ks_ck_version' },
        @{ Id = 'M6_AND_OR'; File = 'doc'; Old = "AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER()"; New = "AS BINARY) OR CAST(SUBSTRING_INDEX(CURRENT_USER()" },
        @{ Id = 'M7_NOT_BINARY'; File = 'doc'; Old = "CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY)"; New = "SUBSTRING_INDEX(CURRENT_USER(), '@', 1) = @ks_account_atteso" },
        @{ Id = 'M8_TOP_LEVEL_DROP'; File = 'doc'; Old = 'SET @ks_conferma = NULL;'; New = "DROP TABLE IF EXISTS vetrina_interna_chiavi;`nSET @ks_conferma = NULL;" },
        @{ Id = 'M4_DISCOUNT_ANY'; File = 'code'; Old = 'Dim discount As Boolean = inOffer AndAlso baseCents > 0 AndAlso shownCents > 0 AndAlso'; New = 'Dim discount As Boolean = inOffer OrElse' },
        @{ Id = 'M9_TITLE_RAW'; File = 'page'; Old = '<asp:Literal ID="ltTitolo" runat="server" Mode="Encode" />'; New = '<asp:Literal ID="ltTitolo" runat="server" Mode="PassThrough" />' },
        @{ Id = 'M10_OLD_PATH'; File = 'code'; Old = '"/Public/assets/images/bollini/"'; New = '"Public/Bollini/"' },
        @{ Id = 'MD1_TESTATA_DENTRO'; File = 'page'; Old = '<div class="ks-vetrina" id="ksVetrina">'; New = '<div class="ks-vetrina" id="ksVetrina"><header class="ks-vetrina-testata"></header>' },
        @{ Id = 'MD2_CODICE_GREZZO'; File = 'code'; Old = 'HttpUtility.HtmlEncode(codice)'; New = 'codice' },
        @{ Id = 'MD3_BOLLINO_SENZA_VERSIONE'; File = 'code'; Old = ' & "?v=" & IO.File.GetLastWriteTimeUtc(bollinoPath).Ticks.ToString(CultureInfo.InvariantCulture)'; New = '' },
        @{ Id = 'MD4_OFFERTA_SEMPRE'; File = 'code'; Old = 'AndAlso KeepStoreVetrinaInterna.ShowsBollino(bollino, discount) Then'; New = 'Then' },
        @{ Id = 'MD5_LOGO_RIPIEGO'; File = 'code'; Old = 'String.Equals(KeepStoreEmailLogo.SafeLogoFileName(logoName), logoName, StringComparison.Ordinal) AndAlso '; New = '' }
    )
    $survived = @()
    foreach ($mu in $mutants) {
        $text = [string]$files[$mu.File]
        if ($text.IndexOf($mu.Old, [StringComparison]::Ordinal) -lt 0) { $survived += ($mu.Id + ' (non trovata)'); continue }
        $copy = $files.Clone(); $copy[$mu.File] = $text.Replace($mu.Old, $mu.New)
        if (Test-Source $copy -Quiet) { $survived += $mu.Id }
    }
    if ($survived.Count -gt 0) { Write-Host ('VETRINA_INTERNA FAIL mutanti sopravvissuti: ' + ($survived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti dei sorgenti uccisi: ' + $mutants.Count)
}

# ---------------------------------------------------------------- (B) funzioni pure compilate
function Test-Rules([string]$src) {
    $fails = New-Object Collections.Generic.List[string]
    $provider = New-Object Microsoft.VisualBasic.VBCodeProvider
    $opt = New-Object CodeDom.Compiler.CompilerParameters
    $opt.GenerateInMemory = $true; $opt.CompilerOptions = '/optionexplicit+ /optionstrict+'
    [void]$opt.ReferencedAssemblies.Add('System.dll')
    $res = $provider.CompileAssemblyFromSource($opt, $src); $provider.Dispose()
    if ($res.Errors.HasErrors) { $fails.Add('U00 compilazione'); return ,$fails }
    $t = $res.CompiledAssembly.GetType('KeepStoreVetrinaInterna')
    $pl = $t.GetMethod('ParsePriceList'); $pk = $t.GetMethod('ParseKey'); $km = $t.GetMethod('KeysMatch'); $al = $t.GetMethod('AllowedPriceList')
    $k1 = ('A1' * 24); $k2 = ('A1' * 23) + 'A2'
    $plCases = @(@('U01 assente', $null, 0), @('U02 uno', [string[]]@('3'), 3), @('U03 zeri', [string[]]@('03'), 3), @('U04 vuoto', [string[]]@(''), -1), @('U05 ripetuto', [string[]]@('1', '1'), -1),
        @('U06 segno', [string[]]@('+1'), -1), @('U07 spazi', [string[]]@(' 1'), -1), @('U08 lettere', [string[]]@('1a'), -1), @('U09 zero', [string[]]@('0'), -1), @('U10 troppo grande', [string[]]@('99999999999'), -1))
    foreach ($k in $plCases) { $v = $pl.Invoke($null, [object[]]@(,$k[1])); if ($v -ne $k[2]) { $fails.Add($k[0] + ' = ' + $v) } }
    $pkCases = @(@('U11 chiave valida', [string[]]@($k1), $k1), @('U12 minuscola', [string[]]@($k1.ToLowerInvariant()), $null), @('U13 corta', [string[]]@($k1.Substring(1)), $null), @('U14 ripetuta', [string[]]@($k1, $k1), $null), @('U15 assente', $null, $null))
    foreach ($k in $pkCases) { $v = $pk.Invoke($null, [object[]]@(,$k[1])); if ($v -ne $k[2]) { $fails.Add($k[0]) } }
    if (-not $km.Invoke($null, [object[]]@($k1, $k1))) { $fails.Add('U16 chiavi uguali') }
    if ($km.Invoke($null, [object[]]@($k1, $k2))) { $fails.Add('U17 ultima cifra diversa') }
    if ($km.Invoke($null, [object[]]@($null, $null))) { $fails.Add('U18 entrambe assenti') }
    if ($km.Invoke($null, [object[]]@($k1.Substring(2), $k1.Substring(2)))) { $fails.Add('U19 lunghezza sbagliata') }
    $alCases = @(@('U20 assente = pubblico', 0, 1, $null, $k1, 1), @('U21 pubblico con chiave sbagliata', 1, 1, $k2, $k1, 1), @('U22 riservato senza chiave', 2, 1, $null, $k1, 0),
        @('U23 riservato chiave sbagliata', 2, 1, $k2, $k1, 0), @('U24 riservato chiave giusta', 2, 1, $k1, $k1, 2), @('U25 riservato senza chiave in archivio', 2, 1, $k1, $null, 0), @('U26 non valido', -1, 1, $k1, $k1, 0), @('U27 pubblico sconosciuto', 0, 0, $k1, $k1, 0),
        @('U28 dopo accesso, pubblico senza chiave', 0, 1, $null, $k1, 0, $true), @('U29 dopo accesso, pubblico chiave sbagliata', 1, 1, $k2, $k1, 0, $true),
        @('U30 dopo accesso, pubblico chiave giusta', 1, 1, $k1, $k1, 1, $true), @('U31 dopo accesso, riservato chiave giusta', 2, 1, $k1, $k1, 2, $true))
    foreach ($k in $alCases) { $v = $al.Invoke($null, [object[]]@($k[1], $k[2], $k[3], $k[4], ($k.Count -gt 6))); if ($v -ne $k[5]) { $fails.Add($k[0] + ' = ' + $v) } }
    $pc = $t.GetMethod('PriceCents'); $pt = $t.GetMethod('PriceText'); $bf = $t.GetMethod('BollinoFileName'); $eur = [string][char]0x20AC
    $pcCases = @(@('U30 12,99', [decimal]12.99, 1299), @('U31 0,05', [decimal]0.05, 5), @('U32 mezzo centesimo in su', [decimal]1.005, 101), @('U33 99999,99', [decimal]99999.99, 9999999), @('U34 zero', [decimal]0, 0), @('U35 nullo', [DBNull]::Value, 0), @('U36 negativo', [decimal]-3, 0), @('U37 double', [double]8.9, 890), @('U38 0,004', [decimal]0.004, 0), @('U39 testo', 'abc', 0))
    foreach ($k in $pcCases) { $v = $pc.Invoke($null, [object[]]@(,$k[1])); if ($v -ne $k[2]) { $fails.Add($k[0] + ' = ' + $v) } }
    $ptCases = @(@('U40 31,90', [long]3190, ('31,90 ' + $eur)), @('U41 migliaia', [long]123456, ('1.234,56 ' + $eur)), @('U42 nessuno', [long]0, ''))
    foreach ($k in $ptCases) { $v = $pt.Invoke($null, [object[]]@(,$k[1])); if ($v -cne $k[2]) { $fails.Add($k[0] + ' = ' + $v) } }
    $bfCases = @(@('U43 semplice', 'novita.png', 'novita.png'), @('U44 spazi', 'super offerta.png', 'super offerta.png'), @('U45 cartella', 'x/y.png', $null), @('U46 indietro', '..\\x.png', $null), @('U47 risalita', '..', $null), @('U48 due punti', 'c:x.png', $null), @('U49 vuoto', '', $null), @('U50 nullo', [DBNull]::Value, $null))
    foreach ($k in $bfCases) { $v = $bf.Invoke($null, [object[]]@(,$k[1])); if ($v -ne $k[2]) { $fails.Add($k[0] + ' = ' + $v) } }
    # VETRINA-INTERNA-DESIGN-1A (decisione del PO 03/12/2026): i 3 bollini di offerta solo con sconto vero; novita e file aggiunti dal PO sempre
    $sb = $t.GetMethod('ShowsBollino')
    if ($null -eq $sb) { $fails.Add('U51 ShowsBollino assente') } else {
        $sbCases = @(@('U51 offerta speciale con sconto', 'offertaSpeciale.gif', $true, $true), @('U52 offerta speciale senza sconto', 'offertaSpeciale.gif', $false, $false),
            @('U53 super offerta senza sconto', 'superOfferta.png', $false, $false), @('U54 sottocosto senza sconto', 'sottocosto.jpg', $false, $false), @('U55 maiuscole senza sconto', 'SOTTOCOSTO.JPG', $false, $false),
            @('U56 novita senza sconto', 'novita.png', $false, $true), @('U57 file del PO senza sconto', 'natale.png', $false, $true), @('U58 sottocosto con sconto', 'sottocosto.jpg', $true, $true))
        foreach ($k in $sbCases) { $v = $sb.Invoke($null, [object[]]@($k[1], $k[2])); if ($v -ne $k[3]) { $fails.Add($k[0] + ' = ' + $v) } }
    }
    return ,$fails
}
$ruleFails = Test-Rules ([string]$files.rules)
if ($ruleFails.Count -gt 0) { foreach ($x in $ruleFails) { Write-Host ('  FAIL ' + $x) }; $sourceOk = $false } else { Write-Host '  ok   regole della vetrina: casi limite' }
if (-not $SkipMutants -and $ruleFails.Count -eq 0) {
    $ruleMutants = @(
        @{ Id = 'MR1_MATCH_ALWAYS'; Old = 'Return diff = 0'; New = 'Return True' },
        @{ Id = 'MR2_KEY_IGNORED'; Old = 'If KeysMatch(keyGiven, keyStored) Then Return effective'; New = 'Return effective' },
        @{ Id = 'MR7_PUBLIC_WITHOUT_KEY'; Old = ' AndAlso Not keyRequired Then'; New = ' Then' },
        @{ Id = 'MR3_SIGN_ALLOWED'; Old = 'NumberStyles.None'; New = 'NumberStyles.Integer' },
        @{ Id = 'MR4_BANKER'; Old = 'MidpointRounding.AwayFromZero'; New = 'MidpointRounding.ToEven' },
        @{ Id = 'MR5_SLASH_ALLOWED'; Old = 'If ch = "/"c OrElse '; New = 'If ' },
        @{ Id = 'MR6_OFFERTA_SEMPRE'; Old = 'Return discount OrElse Not IsOfferBollino(fileName)'; New = 'Return True' }
    )
    $ruleSurvived = @()
    foreach ($mu in $ruleMutants) {
        $s = [string]$files.rules
        if ($s.IndexOf($mu.Old, [StringComparison]::Ordinal) -lt 0) { $ruleSurvived += ($mu.Id + ' (non trovata)'); continue }
        if ((Test-Rules ($s.Replace($mu.Old, $mu.New))).Count -eq 0) { $ruleSurvived += $mu.Id }
    }
    if ($ruleSurvived.Count -gt 0) { Write-Host ('VETRINA_INTERNA FAIL mutanti delle regole sopravvissuti: ' + ($ruleSurvived -join ', ')); exit 1 }
    Write-Host ('  ok   mutanti delle regole uccisi: ' + $ruleMutants.Count)
}
if ($SkipLab) { if (-not $sourceOk) { exit 1 }; Write-Host 'VETRINA_INTERNA PASS (senza sito LAB)'; exit 0 }

# ---------------------------------------------------------------- (C) sito LAB
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
$doc = Read-Repo 'docs\VETRINA_INTERNA_DB_SCRIPTS.md'
$mig = @{}
foreach ($k in @('forward', 'rollback', 'rotazione')) {
    $mm = [regex]::Match($doc, '(?s)## 20261202_VETRINA_INTERNA_KEY_1A_' + $k + '\.sql\r?\n\r?\n```sql\r?\n(.*?)```')
    if (-not $mm.Success) { throw ('script non trovato nel documento: ' + $k) }
    $mig[$k] = ($mm.Groups[1].Value -replace '\r\n', "`n")
}
function With-Params([string]$sql, [string]$db, [string]$acc) {
    $s = [regex]::Replace($sql, "(?m)^SET @ks_database_atteso = 'taikun';$", ("SET @ks_database_atteso = '" + $db + "';"))
    return [regex]::Replace($s, "(?m)^SET @ks_account_atteso = 'ks_taikun';$", ("SET @ks_account_atteso = '" + $acc + "';"))
}
# client con --force (continua dopo un errore): uno script respinto non deve scrivere comunque
function Sql-Force([string]$sql) {
    $f = Join-Path $tmp ('f' + [Guid]::NewGuid().ToString('N') + '.sql'); [IO.File]::WriteAllText($f, $sql, $utf8)
    try { return ((@(& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write -Force) | ForEach-Object { [string]$_ }) -join "`n") } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}
# respinto dal controllo di database e account: con --force il client esce con 0 e prosegue, quindi conta il nome dell'errore e lo stato invariato
function Refused([string]$o) { return ($o -match 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI') }
$siteFiles = @('vetrina_interna.aspx', 'vetrina_interna.aspx.vb', 'App_Code\KeepStoreVetrinaInterna.vb', 'App_Code\KeepStoreContentSecurityPolicy.vb', 'App_Code\StorefrontCanonicalHostPolicy.vb', 'App_Code\KeepStoreSecurity.vb', 'Public\assets\keepstore\css\vetrina-interna.css', 'Public\assets\keepstore\js\vetrina-interna.js')
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles $siteFiles -SiteRoot $SitePath)) { Close-LabSite; exit 1 }   # LAB-SITE-WRITERS-1A: lucchetto comune e sito allineato prima di ogni accesso al LAB
$original = @{}
foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; $original[$f] = if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null } }
function Put-Site([string]$rel, [string]$text) { [IO.File]::WriteAllText((Join-Path $SitePath $rel), $text, $utf8) }
function Sql-Out([string]$sql, [switch]$Write) { return ((@(Invoke-Sql $sql -Write:$Write) | ForEach-Object { [string]$_ }) -join "`n") }
function Table-Exists { return ((Get-Scalar "SELECT COUNT(*) AS ksval FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi';") -eq '1') }
# centesimi per slide (immagini delle cifre, senza euro e virgola), ordinati; slide senza cifre escluse
# centesimi per scheda (VETRINA-INTERNA-REFRESH-1A): attributo data-ks-cents e testo visibile del prezzo devono coincidere; schede senza prezzo escluse
function Page-Cents([string]$html) {
    $chunks = $html -split 'data-ks-slide="1"'
    $out = New-Object Collections.Generic.List[long]
    for ($i = 1; $i -lt $chunks.Length; $i++) {
        $a = [regex]::Match($chunks[$i], 'data-ks-cents="(\d+)"'); $v = [regex]::Match($chunks[$i], 'class="ks-prezzo__importo">([^<]*)<')
        if (-not $a.Success) { continue }
        $seen = -join ([regex]::Matches($v.Groups[1].Value, '\d') | ForEach-Object { $_.Value })
        if ($seen -ne $a.Groups[1].Value) { $out.Add(-1) } else { $out.Add([long]$a.Groups[1].Value) }
    }
    return ,(@($out | Sort-Object))
}
function Db-Cents([int]$l) {
    $o = @(Invoke-Sql ("SELECT CAST(ROUND(p * 100) AS SIGNED) AS c FROM (SELECT IF(v.InOfferta = 1 AND v.OfferteQntMinima = 1, v.PrezzoPromoIvato, v.PrezzoIvato) AS p FROM vetrinainterna vi INNER JOIN vsuperarticoli v ON vi.idArticolo = v.id WHERE v.NListino = $l LIMIT 200) x WHERE p > 0 AND p < 100000;"))
    return ,(@($o | Where-Object { [string]$_ -match '^\d+$' } | ForEach-Object { [long]$_ } | Sort-Object))
}
function Same-Cents($a, $b) {
    if ($a.Count -eq 0 -or $a.Count -ne $b.Count) { return $false }
    for ($i = 0; $i -lt $a.Count; $i++) { if ([Math]::Abs($a[$i] - $b[$i]) -gt 1) { return $false } }
    return $true
}
function Slides([string]$html) { return ([regex]::Matches($html, 'data-ks-slide="1"')).Count }
$tableCreated = $false
$labDb = ''; $labAcc = ''
try {
    if (Table-Exists) { throw 'la tabella vetrina_interna_chiavi esiste gia sul LAB: non la tocco' }
    foreach ($f in $siteFiles) { Put-Site $f (Read-Repo $f) }
    $pub = [int](Get-Scalar "SELECT ListinoDefault AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' ORDER BY id LIMIT 1;")
    $az = Get-Scalar "SELECT id AS ksval FROM aziende WHERE url1 LIKE '%www.taikun.it%' OR url2 LIKE '%www.taikun.it%' ORDER BY id LIMIT 1;"
    $other = [int](Get-Scalar ("SELECT MIN(v.NListino) AS ksval FROM vetrinainterna vi JOIN vsuperarticoli v ON v.id = vi.idArticolo WHERE v.NListino <> " + $pub + ";"))
    $cPub = Db-Cents $pub; $cOther = Db-Cents $other
    Check ($cPub.Count -gt 0 -and -not (Same-Cents $cPub $cOther)) ('V0 listino pubblico ' + $pub + ' e riservato ' + $other + ' con prezzi diversi in vetrina (' + $cPub.Count + ' e ' + $cOther.Count + ' prezzi)')
    $jar = Join-Path $tmp 'v.txt'
    # senza tabella delle chiavi (database non allineato)
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $pub) $jar
    Check ($r.Status -eq 200 -and (Same-Cents (Page-Cents $r.Body) $cPub)) ('V1 listino pubblico: i prezzi mostrati sono quelli del listino ' + $pub + ' (stato ' + $r.Status + ')')
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other) $jar
    Check ($r.Status -eq 404 -and (Slides $r.Body) -eq 0) ('V2 listino riservato senza chiave: 404 senza articoli (stato ' + $r.Status + ')')
    $r = Invoke-Http '/vetrina_interna.aspx' $jar
    Check ($r.Status -eq 200 -and (Same-Cents (Page-Cents $r.Body) $cPub)) ('V3 senza n: listino pubblico (stato ' + $r.Status + ')')
    foreach ($bad in @('abc', '1%20OR%201%3D1', '-1', '%2B1', '', ('1&n=' + $pub))) {
        $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $bad) $jar
        Check ($r.Status -eq 404 -and (Slides $r.Body) -eq 0) ('V4 n=' + $bad + ': 404 senza articoli (stato ' + $r.Status + ')')
    }
    $r = Invoke-Http ('/vetrina_interna.aspx?n=0' + $pub) $jar
    Check ($r.Status -eq 200 -and (Same-Cents (Page-Cents $r.Body) $cPub)) ('V5 n=0' + $pub + ': stesso listino pubblico (stato ' + $r.Status + ')')
    $hdr = & curl.exe --noproxy '*' -sk --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -D - -o NUL ($base + '/vetrina_interna.aspx?n=' + $pub)
    $h = ($hdr -join "`n")
    Check ($h -match '(?im)^Referrer-Policy:\s*strict-origin\s*$' -and $h -match '(?im)^X-Robots-Tag:\s*noindex' -and $h -match '(?im)^Cache-Control:.*no-store') 'V6 referrer ridotto, noindex e no-store sulla vetrina'
    # DB-SCRIPTS-ACCOUNT-GUARD-1A: database o account non prescritti = nessuna scrittura, anche con il client che continua dopo l'errore
    $labDb = Get-Scalar 'SELECT DATABASE() AS ksval;'; $labAcc = Get-Scalar "SELECT SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS ksval;"
    $o = Sql-Out $mig['forward'] -Write
    Check ((Refused $o) -and $o -match 'client exit=1' -and -not (Table-Exists)) 'G0 forward del documento cosi com e sul LAB, client normale: si ferma con errore, nessuna tabella'
    $o = Sql-Force $mig['forward']
    Check ((Refused $o) -and -not (Table-Exists)) 'G1 forward del documento cosi com e (taikun, ks_taikun) sul LAB, client che continua: respinto, nessuna tabella'
    $o = Sql-Force (With-Params $mig['forward'] $labDb 'ks_taikun')
    Check ((Refused $o) -and -not (Table-Exists)) 'G2 database giusto, account diverso: respinto, nessuna tabella'
    $o = Sql-Force (With-Params $mig['forward'] 'altro_database' $labAcc)
    Check ((Refused $o) -and -not (Table-Exists)) 'G3 account giusto, database diverso: respinto, nessuna tabella'
    $o = Sql-Force (With-Params $mig['forward'] $labDb $labAcc.ToUpperInvariant())
    Check ((Refused $o) -and -not (Table-Exists)) 'G4 account con maiuscole diverse: respinto, nessuna tabella'
    # tabella delle chiavi creata con lo script del documento (parametri del LAB)
    $o = Sql-Out (With-Params $mig['forward'] $labDb $labAcc) -Write
    $tableCreated = Table-Exists
    $key = Get-Scalar ("SELECT ChiaveAccesso AS ksval FROM vetrina_interna_chiavi WHERE AziendeId = " + [int]$az + ";")
    Check ($tableCreated -and $o -match 'VETRINA_INTERNA_KEY_FORWARD_OK' -and $key -match '^[0-9A-F]{48}$') 'K0 script forward del documento: tabella e chiave per azienda (chiave non mostrata)'
    $wrong = if ($key.Substring(47) -eq '0') { $key.Substring(0, 47) + '1' } else { $key.Substring(0, 47) + '0' }
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other) $jar
    Check ($r.Status -eq 404 -and (Slides $r.Body) -eq 0) ('K1 riservato senza chiave: 404 (stato ' + $r.Status + ')')
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $wrong) $jar
    Check ($r.Status -eq 404 -and (Slides $r.Body) -eq 0) ('K2 riservato con chiave sbagliata (ultima cifra): 404 (stato ' + $r.Status + ')')
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $key) $jar
    $pc = Page-Cents $r.Body
    Check ($r.Status -eq 200 -and (Same-Cents $pc $cOther) -and -not (Same-Cents $pc $cPub)) ('K3 riservato con la chiave giusta: prezzi del listino ' + $other + ' (stato ' + $r.Status + ')')
    $k3 = $r
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $key + '&k=' + $key) $jar
    Check ($r.Status -eq 404 -and (Slides $r.Body) -eq 0) ('K4 chiave ripetuta: 404 (stato ' + $r.Status + ')')
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $key.ToLowerInvariant()) $jar
    Check ($r.Status -eq 404) ('K5 chiave minuscola: 404 (stato ' + $r.Status + ')')
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $pub + '&k=' + $wrong) $jar
    Check ($r.Status -eq 200 -and (Same-Cents (Page-Cents $r.Body) $cPub)) ('K6 pubblico con chiave sbagliata: si mostra il pubblico (stato ' + $r.Status + ')')
    # POST con il ViewState della pagina riservata, verso il riservato senza chiave
    $f = New-FullFormFile $k3.Body @{}
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other) $jar $f ('/vetrina_interna.aspx?n=' + $other)
    Check ($r.Status -eq 404 -and (Slides $r.Body) -eq 0) ('K7 POST con il ViewState della pagina riservata, senza chiave: 404 (stato ' + $r.Status + ')')
    # mutazioni eseguite sul sito
    if (-not $SkipMutants) {
        $rules = Read-Repo 'App_Code\KeepStoreVetrinaInterna.vb'
        Put-Site 'App_Code\KeepStoreVetrinaInterna.vb' ($rules.Replace('Return diff = 0', 'Return True'))
        $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $wrong) $jar
        Check ($r.Status -eq 200 -and (Slides $r.Body) -gt 0) ('ML1 mutazione "chiave sempre giusta" sul sito: il caso K2 la scopre (stato ' + $r.Status + ')')
        Put-Site 'App_Code\KeepStoreVetrinaInterna.vb' $rules
        $code = Read-Repo 'vetrina_interna.aspx.vb'
        Put-Site 'vetrina_interna.aspx.vb' ($code.Replace('.DefaultValue = allowedPriceListId.ToString(CultureInfo.InvariantCulture)', '.DefaultValue = "' + $other + '"'))
        $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $pub) $jar
        Check ($r.Status -eq 200 -and -not (Same-Cents (Page-Cents $r.Body) $cPub)) ('ML2 mutazione "listino sbagliato dopo il controllo" sul sito: il confronto dei prezzi la scopre (stato ' + $r.Status + ')')
        Put-Site 'vetrina_interna.aspx.vb' $code
    }
    # rollback e rotazione con l'account sbagliato (client che continua): tabella e chiave invariate; rotazione giusta: chiave cambiata
    $o = Sql-Force ("SET @KeepStoreConfirmDropVetrinaKeys = 1;`n" + (With-Params $mig['rollback'] $labDb 'ks_taikun'))
    Check ((Refused $o) -and (Table-Exists)) 'G5 rollback confermato ma account diverso: respinto, tabella presente'
    $rot = $mig['rotazione'].Replace('SET @ks_azienda = NULL;', ('SET @ks_azienda = ' + [int]$az + ';'))
    $o = Sql-Force (With-Params $rot $labDb 'ks_taikun')
    $same = Get-Scalar ("SELECT COUNT(*) AS ksval FROM vetrina_interna_chiavi WHERE AziendeId = " + [int]$az + " AND ChiaveAccesso = '" + $key + "';")
    Check ((Refused $o) -and $same -eq '1') 'G6 rotazione con account diverso: respinta, chiave invariata'
    $o = Sql-Out (With-Params $rot $labDb $labAcc) -Write
    $same = Get-Scalar ("SELECT COUNT(*) AS ksval FROM vetrina_interna_chiavi WHERE AziendeId = " + [int]$az + " AND ChiaveAccesso = '" + $key + "';")
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $key) $jar
    Check ($o -match '(?m)^1\s*$' -and $same -eq '0' -and $r.Status -eq 404) ('G7 rotazione del documento: una chiave cambiata, la vecchia non apre piu il riservato (stato ' + $r.Status + ')')
    $o = Sql-Out (With-Params $mig['rotazione'] $labDb $labAcc) -Write
    Check ($o -match 'KEEPSTORE_STOP_VETRINA_INTERNA_KEY_AZIENDA_MANCANTE') 'G8 rotazione senza numero dell azienda: si ferma'
    # rollback del documento: tabella tolta, la chiave non apre piu il riservato
    $o = Sql-Out ("SET @KeepStoreConfirmDropVetrinaKeys = 1;`n" + (With-Params $mig['rollback'] $labDb $labAcc)) -Write
    $tableCreated = Table-Exists
    $r = Invoke-Http ('/vetrina_interna.aspx?n=' + $other + '&k=' + $key) $jar
    Check (-not $tableCreated -and $o -match 'VETRINA_INTERNA_KEY_ROLLBACK_OK' -and $r.Status -eq 404) ('K8 rollback del documento: tabella tolta e riservato chiuso anche con la vecchia chiave (stato ' + $r.Status + ')')
    $o = Sql-Out (With-Params $mig['rollback'] $labDb $labAcc) -Write
    Check ($o -match 'KEEPSTORE_STOP_VETRINA_INTERNA_KEY_NOT_CONFIRMED') 'K9 rollback senza conferma: si ferma'
    $key = $null
} catch {
    Write-Host ('  FAIL eccezione: ' + $_.Exception.Message); $e2e.Add('eccezione')
} finally {
    if ($tableCreated) { try { $null = Invoke-Sql 'DROP TABLE IF EXISTS vetrina_interna_chiavi;' -Write } catch { $e2e.Add('rollback') } }
    foreach ($f in $siteFiles) { $p = Join-Path $SitePath $f; if ($null -ne $original[$f]) { [IO.File]::WriteAllBytes($p, $original[$f]) } elseif (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    try { Check (-not (Table-Exists)) 'C99 LAB senza la tabella delle chiavi e file del sito rimessi' } catch { $e2e.Add('C99') }
    Close-LabSite
}
if ($e2e.Count -gt 0 -or -not $sourceOk) { Write-Host ('VETRINA_INTERNA FAIL (' + $e2e.Count + ' controlli sul LAB)'); exit 1 }
Write-Host 'VETRINA_INTERNA PASS'
