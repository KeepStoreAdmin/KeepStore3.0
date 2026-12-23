[CmdletBinding()]
param(
    [string]$RepositoryRoot = '',
    [switch]$Lab,
    [switch]$Mutants,
    [string]$CredentialFile = (Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml')
)

# SITE-HTML-WISHLIST-EBAY-RETIRE-1A: il sito non usa piu utenti.genera_html_mail, utenti.genera_html_ebay e utentirapporto.ConOfferta
# (campi ritirati dal PO il 23/12/2026). Accesso, ripresa dell'accesso e registrazione devono funzionare con le colonne presenti e
# dopo la loro cancellazione.
#   (S) sorgenti: i tre nomi restano solo nei tre parametri fissi che la registrazione passa alle routine (la firma li dichiara);
#       niente tasto "Crea HTML"; SELECT e posizioni del profilo di "Resta collegato"; elenchi delle chiavi di sessione; i lettori
#       di SELECT * FROM vlogin leggono solo per nome.
#   (L) -Lab, database LAB LOCALE (127.0.0.1:13317): una vista ombra ks_tmp_hwr_<casuale> = vlogin SENZA la colonna ritirata; le SELECT
#       vere del modulo girano sulla vista ombra; le colonne lette dai tre lettori di SELECT * FROM vlogin esistono nella vista ombra;
#       i parametri dichiarati dalle routine Newutenti e Newutentirapporto sono gli stessi che il sito passa; harness sul vero modulo
#       compilato, due volte: su vlogin (colonna presente) e con il modulo puntato alla vista ombra (colonna assente).
#   (M) -Mutants: mutazioni in memoria che i controlli devono bocciare.
# Solo una vista temporanea ks_tmp_hwr_*, creata con la guardia di identita e cancellata nel finally. Mai produzione. Nessun dato
# personale in output.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $RepositoryRoot) {
    $self = $MyInvocation.MyCommand.Path; if (-not $self) { $self = $PSCommandPath }
    $RepositoryRoot = Split-Path -Parent (Split-Path -Parent ((Resolve-Path -LiteralPath $self).Path))
}
$utf8 = New-Object Text.UTF8Encoding($false)
$retired = '(?i)genera_html_mail|genera_html_ebay|ConOfferta'
$shadow = 'ks_tmp_hwr_' + [Guid]::NewGuid().ToString('N').Substring(0, 10)
$labUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
$labSchema = 'keepstore_regorder_lab_20261025'

function Get-SiteTexts {
    $texts = @{}
    $paths = @(& git -C $RepositoryRoot -c core.quotepath=off ls-files 2>$null)
    foreach ($rel in $paths) {
        if ($rel -notmatch '(?i)\.(aspx|ascx|master|vb|ashx|asax|asmx)$') { continue }
        if ($rel -match '^(Tools|docs|\.ai-review|\.claude|\.github|Database Taikun)/') { continue }
        $full = Join-Path $RepositoryRoot $rel
        if (Test-Path -LiteralPath $full) { $texts[$rel] = [IO.File]::ReadAllText($full, $utf8) }
    }
    return $texts
}

function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start, [StringComparison]::Ordinal); if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length, [StringComparison]::Ordinal); if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}

$script:vloginReaders = [ordered]@{
    'login.aspx.vb (EseguiLogin)'        = @('login.aspx.vb', 'Private Function EseguiLogin(', 'End Function')
    'Page.master.vb (Login)'             = @('Page.master.vb', 'Select * from vlogin where AziendeID=?id', 'End Sub')
    'registrazione.aspx.vb (CaricaDati)' = @('registrazione.aspx.vb', 'cmd.CommandText = "Select * from vlogin where id=?id"', 'dr.Close')
}

function Get-Text([hashtable]$t, [string]$rel) { if ($t.ContainsKey($rel)) { return [string]$t[$rel] } else { return '' } }

# ---------------------------------------------------------------- (S) sorgenti
function Test-Static([hashtable]$t) {
    $fail = New-Object Collections.Generic.List[string]
    if ($t.Count -lt 100) { $fail.Add('S00 elenco dei file del sito non letto'); return $fail }
    $reg = Get-Text $t 'registrazione.aspx.vb'
    $module = Get-Text $t 'App_Code/KeepStoreStaySignedIn.vb'
    $renew = Get-Text $t 'App_Code/KeepStoreSignInSessionRenew.vb'
    $master = Get-Text $t 'Page.master.vb'
    $wl = Get-Text $t 'wishlist.aspx'; $wlVb = Get-Text $t 'wishlist.aspx.vb'

    # S01 i tre nomi: nessuna occorrenza nel sito, tranne i tre parametri fissi della registrazione
    foreach ($rel in ($t.Keys | Sort-Object)) {
        if ($rel -eq 'registrazione.aspx.vb') { continue }
        if ([string]$t[$rel] -match $retired) { $fail.Add('S01 campo ritirato ancora nominato in ' + $rel) }
    }
    $regCode = @($reg -split "`r?`n" | Where-Object { $_ -match $retired -and $_ -notmatch "^\s*'" } | ForEach-Object { $_.Trim() })
    $expected = @(
        'cmd.Parameters.AddWithValue("?pargenera_html_mail", "0")',
        'cmd.Parameters.AddWithValue("?pargenera_html_ebay", "0")',
        'cmd.Parameters.AddWithValue("?parConOfferta", dbNull.value)'
    )
    if ($regCode.Count -ne 3) { $fail.Add('S01 registrazione: attese 3 righe di codice con i parametri fissi, trovate ' + $regCode.Count) }
    foreach ($line in $expected) {
        if (@($regCode | Where-Object { $_ -ieq $line }).Count -ne 1) { $fail.Add('S01 registrazione: parametro fisso assente o cambiato: ' + $line.Substring(0, 46)) }
    }
    $newUtenti = Get-Block $reg 'cmd.CommandText = "Newutenti"' 'cmd.ExecuteNonQuery()'
    $newRapporto = Get-Block $reg 'cmd.CommandText = "Newutentirapporto"' 'cmd.ExecuteNonQuery()'
    if ($newUtenti -notmatch '\?pargenera_html_mail' -or $newUtenti -notmatch '\?pargenera_html_ebay') { $fail.Add('S01 i due parametri non sono nella chiamata di Newutenti') }
    if ($newRapporto -notmatch '\?parConOfferta') { $fail.Add('S01 il parametro non e nella chiamata di Newutentirapporto') }

    # S02 wishlist: niente tasto, niente gestore, niente pagina inesistente
    foreach ($needle in 'LB_crea_html', 'mail_html_entropic', 'Crea HTML') {
        if ($wl.Contains($needle) -or $wlVb.Contains($needle)) { $fail.Add('S02 wishlist: resta ' + $needle) }
    }
    foreach ($rel in $t.Keys) { if ([string]$t[$rel] -match '(?i)mail_html_entropic') { $fail.Add('S02 pagina inesistente ancora citata in ' + $rel) } }
    if ($wl -notmatch 'ID="Selezione_Multipla"') { $fail.Add('S02 wishlist: il tasto dell''aggiunta multipla deve restare') }

    # S03 profilo di "Resta collegato": elenco esatto delle colonne e posizioni
    $load = Get-Block $module 'Public Shared Function LoadSessionProfile(' 'End Function'
    if (-not $load.Contains('"SELECT DISTINCT email, CognomeNome, UltimoAccesso, COALESCE(AbilitaListino,0), DataPassword, CanOrder FROM vlogin "')) { $fail.Add('S03 SELECT del profilo: elenco delle colonne') }
    foreach ($pair in @('profile.Email = reader(0)', 'profile.DisplayName = reader(1)', 'profile.LastAccess = reader(2)', 'Convert.ToInt32(reader(3), CultureInfo.InvariantCulture)', 'profile.PasswordDate = reader(4)', 'profile.CanOrder = reader(5)')) {
        if (-not $load.Contains($pair)) { $fail.Add('S03 posizione del profilo: ' + $pair) }
    }
    if ($load -match 'reader\(6\)') { $fail.Add('S03 il profilo legge una settima colonna') }
    if ($module -match 'MailHtml' -or $master -match 'MailHtml') { $fail.Add('S03 proprieta MailHtml ancora presente') }

    # S04 le altre chiavi di sessione restano (niente cancellazioni in piu)
    $allowed = [regex]::Match($renew, 'Private Shared ReadOnly AllowedExtraKeys As String\(\) = \{([^}]*)\}')
    $allowedKeys = @([regex]::Matches($allowed.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    $wantAllowed = @('AbilitaListino', 'LoginEmail', 'LoginNomeCognome', 'LoginUltimoAccesso', 'DataPassword', 'CanOrder', 'ScadenzaPassword', 'CartPriceRevalidationMessage', 'CartPriceRevalidationChanged')
    if (($allowedKeys -join ',') -cne ($wantAllowed -join ',')) { $fail.Add('S04 AllowedExtraKeys: elenco atteso ' + ($wantAllowed -join ',')) }
    $clear = Get-Block $master 'Private Sub ClearStorefrontAuthenticationState()' 'End Sub'
    $clearList = [regex]::Match($clear, 'Dim authenticationKeys As String\(\) = \{([^}]*)\}')
    $clearKeys = @([regex]::Matches($clearList.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    $wantClear = @('LoginId', 'LoginID', 'LoginEmail', 'LoginNomeCognome', 'LoginUltimoAccesso', 'Login_User', 'UtentiId', 'UtentiID', 'UtentiTipoId', 'AuthenticatedAziendaID', 'AbilitaListino', 'Iva_Utente', 'DescrizioneEsenzioneIva', 'IdEsenzioneIva', 'AbilitatoIvaReverseCharge', 'DataPassword', 'IvaTipo', 'Iva_Vettori')
    if (($clearKeys -join ',') -cne ($wantClear -join ',')) { $fail.Add('S04 chiavi tolte all''uscita: elenco atteso ' + ($wantClear -join ',')) }
    $done = Get-Block $master 'Private Sub CompleteDeviceRestore(' 'End Sub'
    foreach ($key in 'AbilitaListino', 'LoginEmail', 'LoginNomeCognome', 'LoginUltimoAccesso', 'DataPassword', 'CanOrder') {
        if ($done -notmatch ('Me\.Session\("' + $key + '"\) = ')) { $fail.Add('S04 ripresa dell''accesso: chiave mancante ' + $key) }
    }
    if (-not $done.Contains('Me.Session("DataPassword") = profile.PasswordDate')) { $fail.Add('S04 ripresa: data della password dal profilo') }
    if (-not $done.Contains('Me.Session("CanOrder") = If(IsDBNull(profile.CanOrder), CType(1, Object), profile.CanOrder)')) { $fail.Add('S04 ripresa: CanOrder dal profilo') }

    # S05 i tre lettori di SELECT * FROM vlogin leggono solo per nome: togliendo una colonna dalla vista le posizioni scalano
    foreach ($name in $script:vloginReaders.Keys) {
        $block = Get-Block (Get-Text $t $script:vloginReaders[$name][0]) $script:vloginReaders[$name][1] $script:vloginReaders[$name][2]
        if ($block -eq '') { $fail.Add('S05 lettore non trovato: ' + $name); continue }
        if ($block -match '(?i)\bdr(?:\.Item)?\(\s*\d+\s*\)|\bdr\.Get[A-Za-z0-9]+\(\s*\d+\s*\)') { $fail.Add('S05 lettura per posizione in ' + $name) }
    }
    return $fail
}

# ---------------------------------------------------------------- (L) LAB
function Get-ConstSql([string]$block) {
    # La costante "sql" di una funzione VB: letterali concatenati con & su piu righe.
    $m = [regex]::Match($block, 'Const sql As String = ((?:"(?:[^"]|"")*"\s*(?:&\s*)?)+)')
    if (-not $m.Success) { return '' }
    $parts = @([regex]::Matches($m.Groups[1].Value, '"((?:[^"]|"")*)"') | ForEach-Object { $_.Groups[1].Value.Replace('""', '"') })
    return ($parts -join '')
}

function Get-ReaderColumns([string]$block) {
    return @([regex]::Matches($block, '(?i)\bdr(?:\.Item)?\("([A-Za-z_0-9]+)"\)') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } | Sort-Object -Unique)
}

function Get-RoutineParameters([string]$block) {
    return @([regex]::Matches($block, 'AddWithValue\("\?([A-Za-z_0-9]+)"') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } | Sort-Object -Unique)
}

function Invoke-LabScript([string[]]$lines, [switch]$Write) {
    $file = Join-Path $script:work ('lab-' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($file, ($lines -join "`n") + "`n", $utf8)
    $runner = Join-Path $RepositoryRoot 'Tools\Invoke-KeepStoreLabSql.ps1'
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $runner, '-SqlFile', $file, '-Force')
    if ($Write) { $arguments += '-Write' }
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = @(& powershell.exe @arguments 2>&1 | ForEach-Object { ([string]$_) -split "`r?`n" }) } finally { $ErrorActionPreference = $old }
    return $out
}

function Set-ShadowView([switch]$Remove) {
    # Ogni DDL passa da PREPARE con la guardia di identita: su un database diverso dal LAB diventa SELECT 0.
    $guard = "@@server_uuid='" + $labUuid + "' AND DATABASE()='" + $labSchema + "'"
    $lines = New-Object Collections.Generic.List[string]
    $lines.Add('SET SESSION group_concat_max_len = 100000;')
    $lines.Add("SET @ks_sql = IF(" + $guard + ", 'DROP VIEW IF EXISTS " + $shadow + "', 'SELECT 0');")
    $lines.Add('PREPARE ks_s FROM @ks_sql; EXECUTE ks_s; DEALLOCATE PREPARE ks_s;')
    if (-not $Remove) {
        $lines.Add("SET @ks_sql = IF(" + $guard + ", CONCAT('CREATE VIEW " + $shadow + " AS SELECT ', (SELECT GROUP_CONCAT(CONCAT('``', COLUMN_NAME, '``') ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='vlogin' AND LOWER(COLUMN_NAME) NOT IN ('genera_html_mail','genera_html_ebay')), ' FROM vlogin'), 'SELECT 0');")
        $lines.Add('PREPARE ks_s FROM @ks_sql; EXECUTE ks_s; DEALLOCATE PREPARE ks_s;')
    }
    $lines.Add("SELECT 'KS_SHADOW' AS ks_tag, COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='" + $shadow + "';")
    $out = Invoke-LabScript $lines.ToArray() -Write
    $line = $out | Where-Object { $_ -like "KS_SHADOW`t*" } | Select-Object -First 1
    $want = if ($Remove) { '0' } else { '1' }
    return ([string]$line -eq ("KS_SHADOW`t" + $want)) -and (@($out | Where-Object { $_ -match 'ERROR \d+' }).Count -eq 0)
}

function Test-LabHarnessBoth([string]$moduleText) {
    $fail = New-Object Collections.Generic.List[string]
    foreach ($p in (Test-LabHarness $moduleText 'colonna presente')) { $fail.Add($p) }
    $redirected = [regex]::Replace($moduleText, '\bFROM vlogin\b', ('FROM ' + $shadow))
    if ($redirected -ceq $moduleText) { $fail.Add('L03 harness: il modulo non legge vlogin') }
    else { foreach ($p in (Test-LabHarness $redirected 'colonna assente')) { $fail.Add($p) } }
    return $fail
}

function Test-LabContract([hashtable]$t) {
    $fail = New-Object Collections.Generic.List[string]
    $module = Get-Text $t 'App_Code/KeepStoreStaySignedIn.vb'
    $probes = [ordered]@{
        'LoadSessionProfile' = Get-ConstSql (Get-Block $module 'Public Shared Function LoadSessionProfile(' 'End Function')
        'LoadAccount'        = Get-ConstSql (Get-Block $module 'Public Shared Function LoadAccount(' 'End Function')
    }
    $lines = New-Object Collections.Generic.List[string]
    $lines.Add('SET SESSION group_concat_max_len = 100000;')
    $probeLine = @{}
    foreach ($name in $probes.Keys) {
        $sql = [string]$probes[$name]
        if ($sql -eq '' -or $sql -notmatch '\bFROM vlogin\b') { $fail.Add('L01 SELECT non estratta dal sorgente: ' + $name); continue }
        $sql = [regex]::Replace($sql, '\bvlogin\b', $shadow)
        $sql = [regex]::Replace($sql, '\?[A-Za-z_0-9]+', '0')
        $lines.Add($sql + ';')
        $probeLine[$lines.Count + 1] = $name   # +1: in sola lettura lo strumento del LAB antepone una riga allo script
    }
    $lines.Add("SELECT 'KS_GUARD' AS ks_tag, IF(@@server_uuid='" + $labUuid + "' AND DATABASE()='" + $labSchema + "', 1, 0), VERSION();")
    $lines.Add("SELECT 'KS_COLS_REAL' AS ks_tag, GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='vlogin';")
    $lines.Add("SELECT 'KS_COLS_SHADOW' AS ks_tag, GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='" + $shadow + "';")
    $lines.Add("SELECT 'KS_PAR' AS ks_tag, SPECIFIC_NAME, GROUP_CONCAT(LOWER(PARAMETER_NAME) ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA=DATABASE() AND SPECIFIC_NAME IN ('Newutenti','Newutentirapporto') AND PARAMETER_NAME IS NOT NULL GROUP BY SPECIFIC_NAME;")

    $out = Invoke-LabScript $lines.ToArray()
    $rows = @{}
    foreach ($line in $out) {
        $cells = $line -split "`t"
        if ($cells.Count -ge 2 -and $cells[0] -cmatch '^KS_[A-Z_]+$') {
            if ($cells[0] -eq 'KS_PAR') { $rows['KS_PAR:' + $cells[1].ToLowerInvariant()] = $cells[2] } else { $rows[$cells[0]] = ($cells[1..($cells.Count - 1)] -join "`t") }
        }
    }
    if (-not $rows.ContainsKey('KS_GUARD') -or -not ([string]$rows['KS_GUARD']).StartsWith('1')) { $fail.Add('L00 il database non e il LAB o lo script non e partito'); return $fail }
    $errors = @($out | ForEach-Object { [regex]::Matches($_, 'ERROR (\d+) \([0-9A-Z]+\) at line (\d+)') } | ForEach-Object { $_ })
    foreach ($e in $errors) {
        $n = [int]$e.Groups[2].Value
        if ($probeLine.ContainsKey($n)) { $fail.Add('L01 la SELECT di ' + $probeLine[$n] + ' non gira senza la colonna ritirata (errore MySQL ' + $e.Groups[1].Value + ')') }
        else { $fail.Add('L00 errore MySQL ' + $e.Groups[1].Value + ' alla riga ' + $n + ' dello script di prova') }
    }
    if (-not $rows.ContainsKey('KS_COLS_REAL') -or -not $rows.ContainsKey('KS_COLS_SHADOW')) { $fail.Add('L02 colonne delle viste non lette'); return $fail }
    $real = @(([string]$rows['KS_COLS_REAL']) -split ','); $shadowCols = @(([string]$rows['KS_COLS_SHADOW']) -split ',')
    if ($real.Count -lt 40 -or $shadowCols.Count -lt 40 -or $shadowCols -contains 'genera_html_mail') { $fail.Add('L02 vista ombra non valida') }

    # L02 le colonne lette dall'accesso (SELECT * FROM vlogin) esistono anche senza la colonna ritirata
    $readers = [ordered]@{}
    foreach ($name in $script:vloginReaders.Keys) { $readers[$name] = Get-ReaderColumns (Get-Block (Get-Text $t $script:vloginReaders[$name][0]) $script:vloginReaders[$name][1] $script:vloginReaders[$name][2]) }
    foreach ($name in $readers.Keys) {
        $cols = @($readers[$name])
        if ($cols.Count -lt 12) { $fail.Add('L02 colonne lette non estratte: ' + $name); continue }
        $missingReal = @($cols | Where-Object { $real -notcontains $_ })
        $missingShadow = @($cols | Where-Object { $shadowCols -notcontains $_ })
        $new = @($missingShadow | Where-Object { $missingReal -notcontains $_ })
        if ($new.Count -gt 0) { $fail.Add('L02 ' + $name + ' legge una colonna che non esistera piu: ' + ($new -join ',')) }
    }

    # L04 firma delle routine nel LAB = parametri passati dal sito (per nome)
    $reg = Get-Text $t 'registrazione.aspx.vb'
    $calls = [ordered]@{
        'newutenti'         = Get-RoutineParameters (Get-Block $reg 'cmd.CommandText = "Newutenti"' 'cmd.ExecuteNonQuery()')
        'newutentirapporto' = Get-RoutineParameters (Get-Block $reg 'cmd.CommandText = "Newutentirapporto"' 'cmd.ExecuteNonQuery()')
    }
    foreach ($name in $calls.Keys) {
        if (-not $rows.ContainsKey('KS_PAR:' + $name)) { $fail.Add('L04 parametri della routine non letti: ' + $name); continue }
        $declared = @(([string]$rows['KS_PAR:' + $name]) -split ',' | Sort-Object -Unique)
        $passed = @($calls[$name])
        $notPassed = @($declared | Where-Object { $passed -notcontains $_ })
        $notDeclared = @($passed | Where-Object { $declared -notcontains $_ })
        if ($notPassed.Count -gt 0) { $fail.Add('L04 ' + $name + ': la routine dichiara parametri che il sito non passa: ' + ($notPassed -join ',')) }
        if ($notDeclared.Count -gt 0) { $fail.Add('L04 ' + $name + ': il sito passa parametri che la routine non dichiara: ' + ($notDeclared -join ',')) }
    }
    return $fail
}

function Test-LabHarness([string]$moduleText, [string]$label) {
    $fail = New-Object Collections.Generic.List[string]
    $dir = Join-Path $script:work ('h-' + [Guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $dir)
    $bin = Join-Path $RepositoryRoot 'Bin'
    foreach ($dep in 'MySql.Data.dll', 'Google.Protobuf.dll', 'BouncyCastle.Cryptography.dll', 'System.Buffers.dll', 'System.Memory.dll', 'System.Numerics.Vectors.dll', 'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll') {
        if (Test-Path -LiteralPath (Join-Path $bin $dep)) { Copy-Item -LiteralPath (Join-Path $bin $dep) -Destination $dir -Force }
    }
    $cfg = @'
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <startup><supportedRuntime version="v4.0" sku=".NETFramework,Version=v4.8"/></startup>
  <runtime>
    <assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">
      <dependentAssembly><assemblyIdentity name="System.Threading.Tasks.Extensions" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.2.4.0" newVersion="4.2.4.0"/></dependentAssembly>
      <dependentAssembly><assemblyIdentity name="System.Buffers" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>
      <dependentAssembly><assemblyIdentity name="System.Memory" publicKeyToken="cc7b13ffcd2ddd51" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.0.5.0" newVersion="4.0.5.0"/></dependentAssembly>
      <dependentAssembly><assemblyIdentity name="System.Runtime.CompilerServices.Unsafe" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-6.0.3.0" newVersion="6.0.3.0"/></dependentAssembly>
      <dependentAssembly><assemblyIdentity name="System.Numerics.Vectors" publicKeyToken="b03f5f7f11d50a3a" culture="neutral"/><bindingRedirect oldVersion="0.0.0.0-4.1.6.0" newVersion="4.1.6.0"/></dependentAssembly>
    </assemblyBinding>
  </runtime>
</configuration>
'@
    $exe = Join-Path $dir 'HtmlWishlistEbayRetireLabHarness.exe'
    [IO.File]::WriteAllText($exe + '.config', $cfg, $utf8)
    $moduleFile = Join-Path $dir 'KeepStoreStaySignedIn.vb'
    [IO.File]::WriteAllText($moduleFile, $moduleText, $utf8)
    $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $null = & $vbc /nologo /target:exe /optionexplicit+ /out:$exe ('/reference:' + (Join-Path $bin 'MySql.Data.dll')) /reference:System.dll /reference:System.Data.dll /reference:System.Core.dll (Join-Path $RepositoryRoot 'Tools\HtmlWishlistEbayRetireLabHarness.vb') $moduleFile 2>&1
        $compiled = ($LASTEXITCODE -eq 0) -and (Test-Path -LiteralPath $exe)
    } finally { $ErrorActionPreference = $old }
    if (-not $compiled) { $fail.Add('L03 harness (' + $label + '): compilazione del modulo fallita'); return $fail }
    $cred = Import-Clixml -LiteralPath $CredentialFile
    if ($cred -isnot [pscredential]) { throw 'CREDENTIAL_FILE_NOT_PSCREDENTIAL' }
    $plain = $cred.GetNetworkCredential().Password
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $exe; $info.UseShellExecute = $false; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true; $info.CreateNoWindow = $true
    $info.EnvironmentVariables['KS_LAB_USER'] = $cred.UserName
    $info.EnvironmentVariables['KS_LAB_PWD'] = $plain
    $proc = [Diagnostics.Process]::Start($info)
    $errTask = $proc.StandardError.ReadToEndAsync()
    $stdout = $proc.StandardOutput.ReadToEnd()
    if (-not $proc.WaitForExit(90000)) { try { $proc.Kill() } catch { }; $fail.Add('L03 harness (' + $label + '): tempo scaduto'); return $fail }
    $code = $proc.ExitCode
    if ($plain) { $stdout = $stdout.Replace($plain, '<hidden>') }
    $plain = $null; $cred = $null
    $lines = @($stdout -split "`r?`n" | Where-Object { $_ -ne '' })
    foreach ($line in ($lines | Where-Object { $_ -match '^(FAIL |HARNESS_ERROR|NOT_LAB|MISSING_ENVIRONMENT)' })) { $fail.Add('L03 harness (' + $label + '): ' + $line) }
    $summary = $lines | Where-Object { $_ -match '^HWR_HARNESS_CHECKS=' } | Select-Object -Last 1
    if ($code -ne 0 -or -not ($summary -match '^HWR_HARNESS_CHECKS=10 FAIL=0$')) { if ($fail.Count -eq 0) { $fail.Add('L03 harness (' + $label + '): esito ' + $summary) } }
    return $fail
}

# ---------------------------------------------------------------- esecuzione
$script:work = Join-Path ([IO.Path]::GetTempPath()) ('ks-hwr-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $script:work)
$failed = 0
$script:shadowCreated = $false
try {
    $texts = Get-SiteTexts
    if ($Lab) {
        if (-not (Test-Path -LiteralPath $CredentialFile)) { throw ('LAB_PREREQUISITE_MISSING ' + $CredentialFile) }
        $id = Invoke-LabScript @("SELECT 'KS_ID' AS ks_tag, @@server_uuid, DATABASE(), VERSION();")
        $idLine = $id | Where-Object { $_ -like "KS_ID`t*" } | Select-Object -First 1
        if (-not $idLine -or $idLine -notlike ("KS_ID`t" + $labUuid + "`t" + $labSchema + "`t*")) { throw 'LAB_IDENTITY_NOT_CONFIRMED' }
        'LAB: ' + (($idLine -split "`t")[3])
        $script:shadowCreated = $true
        if (-not (Set-ShadowView)) { throw 'LAB_SHADOW_VIEW_NOT_CREATED' }
    }

    $problems = New-Object Collections.Generic.List[string]
    foreach ($p in (Test-Static $texts)) { $problems.Add($p) }
    if ($Lab) {
        foreach ($p in (Test-LabContract $texts)) { $problems.Add($p) }
        foreach ($p in (Test-LabHarnessBoth (Get-Text $texts 'App_Code/KeepStoreStaySignedIn.vb'))) { $problems.Add($p) }
    }
    if ($problems.Count -eq 0) { 'OK   candidato: sorgenti' + $(if ($Lab) { ', contratto sul LAB e harness' } else { '' }) }
    else { $failed += $problems.Count; $problems | ForEach-Object { 'FAIL ' + $_ } }

    if ($Mutants) {
        $nl = "`r`n"
        $mutationList = @(
            @{ N = 'M1 accesso: la pagina rilegge il campo'; F = 'login.aspx.vb'; Old = '                        Session("Listino") = authenticatedPriceListId'; New = '                        Session("genera_html_mail") = dr.Item("genera_html_mail")' + $nl + '                        Session("Listino") = authenticatedPriceListId' },
            @{ N = 'M2 master: il modulo di accesso rilegge il campo'; F = 'Page.master.vb'; Old = '                Me.Session("Listino") = dr.Item("listino")'; New = '                Me.Session("genera_html_mail") = dr.Item("genera_html_mail")' + $nl + '                Me.Session("Listino") = dr.Item("listino")' },
            @{ N = 'M3 profilo: la colonna torna nella SELECT'; F = 'App_Code/KeepStoreStaySignedIn.vb'; Old = 'COALESCE(AbilitaListino,0), DataPassword, CanOrder FROM vlogin'; New = 'COALESCE(AbilitaListino,0), genera_html_mail, DataPassword, CanOrder FROM vlogin' },
            @{ N = 'M4 profilo: posizioni scambiate'; F = 'App_Code/KeepStoreStaySignedIn.vb'; Old = 'profile.PasswordDate = reader(4)'; New = 'profile.PasswordDate = reader(5)'; Old2 = 'profile.CanOrder = reader(5)'; New2 = 'profile.CanOrder = reader(4)' },
            @{ N = 'M5 registrazione: parametro della routine tolto'; F = 'registrazione.aspx.vb'; Old = '            cmd.Parameters.AddWithValue("?parConOfferta", dbNull.value)' + $nl; New = '' },
            @{ N = 'M6 registrazione: parametro HTML tolto'; F = 'registrazione.aspx.vb'; Old = '            cmd.Parameters.AddWithValue("?pargenera_html_ebay", "0")' + $nl; New = '' },
            @{ N = 'M7 wishlist: il tasto torna'; F = 'wishlist.aspx'; Old = 'OnClick="Selezione_Multipla_Click" />'; New = 'OnClick="Selezione_Multipla_Click" />' + $nl + '<asp:LinkButton ID="LB_crea_html" runat="server">Crea HTML</asp:LinkButton>' },
            @{ N = 'M9 accesso: lettura per posizione'; F = 'login.aspx.vb'; Old = 'Session("LoginEmail") = dr.Item("email")'; New = 'Session("LoginEmail") = dr(3)' },
            @{ N = 'M8 chiavi: una chiave vicina tolta per errore'; F = 'App_Code/KeepStoreSignInSessionRenew.vb'; Old = '"DataPassword", "CanOrder", "ScadenzaPassword"'; New = '"CanOrder", "ScadenzaPassword"' }
        )
        $baseModule = Get-Text $texts 'App_Code/KeepStoreStaySignedIn.vb'
        foreach ($m in $mutationList) {
            $source = Get-Text $texts $m.F
            if (-not $source.Contains($m.Old)) { $failed++; 'FAIL ' + $m.N + ': mutazione non applicabile'; continue }
            $changed = $source.Replace($m.Old, $m.New)
            if ($m.ContainsKey('Old2')) { if (-not $changed.Contains($m.Old2)) { $failed++; 'FAIL ' + $m.N + ': mutazione non applicabile'; continue }; $changed = $changed.Replace($m.Old2, $m.New2) }
            $copy = @{}; foreach ($k in $texts.Keys) { $copy[$k] = $texts[$k] }; $copy[$m.F] = $changed
            $staticHits = @(Test-Static $copy)
            $labHits = @()
            if ($Lab) {
                $labHits = @(Test-LabContract $copy)
                $mutModule = Get-Text $copy 'App_Code/KeepStoreStaySignedIn.vb'
                if ($mutModule -cne $baseModule) { $labHits += @(Test-LabHarnessBoth $mutModule) }
            }
            $ids = @(($staticHits + $labHits) | ForEach-Object { ([string]$_).Substring(0, 3) } | Sort-Object -Unique)
            if ($ids.Count -gt 0) { 'OK   ' + $m.N + ' -> bocciata da ' + ($ids -join ' ') } else { $failed++; 'FAIL ' + $m.N + ': NON bocciata' }
        }
    }
} finally {
    if ($script:shadowCreated) { if (-not (Set-ShadowView -Remove)) { $failed++; 'FAIL L00 la vista ombra ' + $shadow + ' non e stata cancellata' } }
    Remove-Item -LiteralPath $script:work -Recurse -Force -ErrorAction SilentlyContinue
}

'HTML_WISHLIST_EBAY_RETIRE FAIL=' + $failed
if ($failed -gt 0) { exit 1 }
