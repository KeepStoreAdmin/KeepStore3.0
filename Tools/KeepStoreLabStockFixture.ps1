# LAB-STOCK-FIXTURE-1A - dati di prova sul database LAB (giacenze di magazzino 1 / TCId -1 e visite degli articoli):
# fotografia con QUOTE, impostazione completa con rilettura, ripristino dai valori letti con confronto esatto (<=>, NULL compresi),
# diario su disco per un processo interrotto. Uso, DOPO Enter-LabSiteTest e dopo KeepStoreLabSiteHttp.ps1 ($labSql, $tmp, $utf8):
#   . (Join-Path $PSScriptRoot 'KeepStoreLabStockFixture.ps1')
#   $fx = Start-LabFixture                                     # LAB giusto; se c'e un diario rimasto, rimette prima quelle righe
#   $g = Add-StockSnapshot $fx @(20063)                        # una sola riga magazzino 1 / TCId -1 per articolo; diario scritto
#   try { Set-StockRow $g[20063] ([ordered]@{ Giacenza = 11; Impegnata = 7; InOrdine = 30 }); ... }
#   finally { $restored = Restore-LabFixture $fx }             # vero solo se ogni riga e di nuovo identica; poi il diario sparisce
# Ogni scrittura porta la guardia @@server_uuid del LAB; ogni chiamata SQL controlla l'uscita del client. Solo ASCII.
# LAB-STOCK-FIXTURE-1B: righe di prova inserite (Add-OwnedStockRow, mai magazzino 1 / TCId -1): intenzione nel diario PRIMA
# dell'INSERT, riga marcata con ScortaMinima = sentinella e id oltre il massimo letto prima; il ripristino la cancella solo con tutti
# questi segni ed e idempotente (vale anche se l'INSERT non e avvenuto).

$script:FixtureLabUuid = '1167ebae-d0c0-11f1-b348-9c7bef540c10'
$script:FixtureJournal = 'C:\Temp\KeepStoreLabStockFixture.pending.txt'
$script:FixtureColumns = @{
    'articoli_giacenze' = @('Giacenza', 'InOrdine', 'Disponibilita', 'Impegnata', 'ScortaMinima')
    'articoli' = @('visite')
}
$script:FixtureAssignPattern = "^[A-Za-z]+ = ('-?[0-9]+(\.[0-9]+)?'|NULL)(, [A-Za-z]+ = ('-?[0-9]+(\.[0-9]+)?'|NULL))*$"
$script:FixtureOwnedPattern = '^OWNED MagazziniId=([0-9]+) TCId=(-?[0-9]+)$'
$script:FixtureOwnedSentinel = '4242.42424'

# Come Invoke-Sql di KeepStoreLabSiteHttp.ps1, ma si ferma se il client SQL esce con un codice diverso da 0.
function Invoke-SqlChecked([string]$sql, [switch]$Write) {
    $f = Join-Path $tmp ('c' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($f, $sql, $utf8)
    try {
        if ($Write) { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f -Write }
        else { $o = & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labSql -SqlFile $f }
        $code = $LASTEXITCODE
    } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    if ($code -ne 0) { throw ('LAB_SQL_FAILED exit=' + $code) }
    return @($o)
}
function Get-SqlCheckedScalar([string]$sql, [switch]$Write) {
    $o = @(Invoke-SqlChecked $sql -Write:$Write)
    for ($i = 0; $i -lt $o.Count - 1; $i++) { if ([string]$o[$i] -eq 'ksval') { return ([string]$o[$i + 1]).Trim() } }
    throw 'LAB_SQL_NO_VALUE'
}

function Get-FixtureWhere($e) {
    if ($e.Table -eq 'articoli_giacenze') { return "id = $($e.Id) AND ArticoliId = $($e.Article) AND MagazziniId = 1 AND TCId = -1" }
    return "id = $($e.Id)"
}
# "Giacenza = '8.00000', InOrdine = NULL" -> "(Giacenza <=> '8.00000' AND InOrdine <=> NULL)": uguaglianza esatta dei DOUBLE, NULL compresi.
function Get-FixtureEqualSql([string]$assign) { return '(' + $assign.Replace(' = ', ' <=> ').Replace(', ', ' AND ') + ')' }

function Test-FixtureEntry($e) {
    if (-not $script:FixtureColumns.ContainsKey($e.Table)) { return $false }
    $owned = [regex]::Match($e.Assign, $script:FixtureOwnedPattern)
    if ($owned.Success) { return ($e.Table -eq 'articoli_giacenze' -and -not ($owned.Groups[1].Value -eq '1' -and $owned.Groups[2].Value -eq '-1')) }
    if ($e.Assign -notmatch $script:FixtureAssignPattern) { return $false }
    foreach ($part in $e.Assign.Split(',')) { if ($script:FixtureColumns[$e.Table] -notcontains $part.Trim().Split(' ')[0]) { return $false } }
    return $true
}

function Write-FixtureJournal($fx) {
    $lines = @($fx | ForEach-Object { $_.Table + '|' + $_.Id + '|' + $_.Article + '|' + $_.Assign })
    # File temporaneo e poi sostituzione: un processo ucciso a meta scrittura non lascia un diario troncato.
    $part = $script:FixtureJournal + '.part'
    [IO.File]::WriteAllLines($part, [string[]]$lines, (New-Object Text.ASCIIEncoding))
    if ([IO.File]::Exists($script:FixtureJournal)) { [IO.File]::Replace($part, $script:FixtureJournal, [NullString]::Value) } else { [IO.File]::Move($part, $script:FixtureJournal) }
}

function Restore-FixtureEntries($entries) {
    $ok = $true
    foreach ($e in $entries) {
        try {
            if (-not (Test-FixtureEntry $e)) { throw 'LAB_FIXTURE_ENTRY_INVALID' }
            $owned = [regex]::Match($e.Assign, $script:FixtureOwnedPattern)
            if ($owned.Success) {
                # Riga di prova: si cancella solo con articolo, magazzino, TCId, id oltre il massimo letto prima e sentinella; mai la canonica.
                $ownWhere = "ArticoliId = $($e.Article) AND MagazziniId = $($owned.Groups[1].Value) AND TCId = $($owned.Groups[2].Value) AND id > $($e.Id) AND NOT (MagazziniId = 1 AND TCId = -1)"
                $null = Invoke-SqlChecked ("DELETE FROM articoli_giacenze WHERE $ownWhere AND ScortaMinima <=> '$($script:FixtureOwnedSentinel)' AND @@server_uuid = '$($script:FixtureLabUuid)';") -Write
                if ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM articoli_giacenze WHERE $ownWhere;") -ne '0') { $ok = $false }
                continue
            }
            $where = Get-FixtureWhere $e
            $null = Invoke-SqlChecked ("UPDATE $($e.Table) SET $($e.Assign) WHERE $where AND @@server_uuid = '$($script:FixtureLabUuid)';") -Write
            if ((Get-SqlCheckedScalar ("SELECT COUNT(*) AS ksval FROM $($e.Table) WHERE $where AND " + (Get-FixtureEqualSql $e.Assign) + ';')) -ne '1') { $ok = $false }
        } catch { $ok = $false }
    }
    return $ok
}

# LAB giusto e nessun diario rimasto: un diario e una fotografia di un processo interrotto prima del ripristino, si rimette ora.
function Start-LabFixture {
    if ((Get-SqlCheckedScalar 'SELECT @@server_uuid AS ksval;') -ne $script:FixtureLabUuid) { throw 'LAB_IDENTITY' }
    if ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM information_schema.TRIGGERS WHERE EVENT_OBJECT_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'articoli_giacenze';") -ne '0') { throw 'LAB_TRIGGERS_PRESENT' }
    if ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND LOWER(EXTRA) LIKE '%on update%';") -ne '0') { throw 'LAB_ON_UPDATE_COLUMNS' }
    if ([IO.File]::Exists($script:FixtureJournal)) {
        $pending = @([IO.File]::ReadAllLines($script:FixtureJournal) | Where-Object { $_ -ne '' } | ForEach-Object {
            $p = $_.Split('|')
            if ($p.Count -ne 4 -or $p[1] -notmatch '^[0-9]+$' -or $p[2] -notmatch '^[0-9]+$') { throw 'LAB_FIXTURE_JOURNAL_INVALID' }
            [pscustomobject]@{ Table = $p[0]; Id = [int]$p[1]; Article = [int]$p[2]; Assign = $p[3] }
        })
        if (-not (Restore-FixtureEntries $pending)) { throw ('LAB_FIXTURE_PENDING_RESTORE_FAILED ' + $script:FixtureJournal) }
        Remove-Item -LiteralPath $script:FixtureJournal -Force
        Write-Host ('  nota: ripristinate ' + $pending.Count + ' righe dal diario di un test interrotto')
    }
    return ,(New-Object Collections.Generic.List[object])   # virgola: una lista vuota non si srotola in $null
}

function Add-FixtureEntries($fx, [string]$table, [string]$keySql, [int[]]$articleIds) {
    $assign = ($script:FixtureColumns[$table] | ForEach-Object { "CONCAT('$_ = ', QUOTE($_))" }) -join ', '
    $list = ($articleIds | ForEach-Object { [string]$_ }) -join ','
    $raw = Get-SqlCheckedScalar ("SELECT COALESCE(GROUP_CONCAT(CONCAT($keySql, '#', id, '#', CONCAT_WS(', ', $assign)) ORDER BY id SEPARATOR '~'), '') AS ksval FROM $table WHERE $keySql IN ($list)" +
        $(if ($table -eq 'articoli_giacenze') { ' AND MagazziniId = 1 AND TCId = -1' } else { '' }) + ';')
    $byArticle = @{}
    foreach ($part in @($raw.Split('~') | Where-Object { $_ -ne '' })) {
        $p = $part.Split('#')
        $e = [pscustomobject]@{ Table = $table; Id = [int]$p[1]; Article = [int]$p[0]; Assign = $p[2] }
        if ($byArticle.ContainsKey($e.Article)) { throw ('LAB_FIXTURE_SHAPE piu righe per ' + $e.Article + ' in ' + $table) }
        if (-not (Test-FixtureEntry $e)) { throw ('LAB_FIXTURE_ENTRY_INVALID ' + $e.Article) }
        $byArticle[$e.Article] = $e
    }
    foreach ($art in $articleIds) { if (-not $byArticle.ContainsKey($art)) { throw ('LAB_FIXTURE_SHAPE nessuna riga per ' + $art + ' in ' + $table) } }
    foreach ($art in $articleIds) { $fx.Add($byArticle[$art]) }
    Write-FixtureJournal $fx
    return $byArticle
}
function Add-StockSnapshot($fx, [int[]]$articleIds) { return (Add-FixtureEntries $fx 'articoli_giacenze' 'ArticoliId' $articleIds) }

# Riga di prova nuova (mai magazzino 1 / TCId -1): se una riga per articolo, magazzino e TCId c'e gia ci si ferma (mai adottarla).
# L'intenzione va nel diario prima dell'INSERT; l'id si legge nella stessa chiamata (stessa sessione) e deve superare il massimo letto prima.
function Add-OwnedStockRow($fx, [int]$article, [int]$warehouse, [int]$tcid, $values) {
    if ($warehouse -eq 1 -and $tcid -eq -1) { throw 'LAB_OWNED_CANONICAL_ROW' }
    $key = "ArticoliId = $article AND MagazziniId = $warehouse AND TCId = $tcid"
    if ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM articoli_giacenze WHERE $key;") -ne '0') { throw ('LAB_OWNED_ROW_EXISTS ' + $article + '/' + $warehouse + '/' + $tcid) }
    $max = [int](Get-SqlCheckedScalar 'SELECT COALESCE(MAX(id), 0) AS ksval FROM articoli_giacenze;')
    $fx.Add([pscustomobject]@{ Table = 'articoli_giacenze'; Id = $max; Article = $article; Assign = "OWNED MagazziniId=$warehouse TCId=$tcid" })
    Write-FixtureJournal $fx
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $cols = @('MagazziniId', 'ArticoliId', 'TCid', 'ScortaMinima'); $vals = @([string]$warehouse, [string]$article, [string]$tcid, "'$($script:FixtureOwnedSentinel)'")
    foreach ($k in $values.Keys) {
        if (@('Giacenza', 'InOrdine', 'Disponibilita', 'Impegnata') -notcontains $k) { throw ('LAB_SET_UNKNOWN_COLUMN ' + $k) }
        $cols += $k; $vals += ("'" + ([decimal]$values[$k]).ToString($inv) + "'")
    }
    $r = Get-SqlCheckedScalar -Write ("INSERT INTO articoli_giacenze (" + ($cols -join ', ') + ") SELECT " + ($vals -join ', ') + " FROM DUAL WHERE @@server_uuid = '$($script:FixtureLabUuid)';" +
        " SELECT CONCAT(ROW_COUNT(), '|', LAST_INSERT_ID()) AS ksval;")
    $p = $r.Split('|')
    if ($p.Count -ne 2 -or $p[0] -ne '1' -or [int]$p[1] -le $max) { throw ('LAB_OWNED_INSERT_FAILED ' + $r) }
    return [int]$p[1]
}
function Add-VisitsSnapshot($fx, [int[]]$articleIds) { return (Add-FixtureEntries $fx 'articoli' 'id' $articleIds) }

# Imposta i campi indicati (numeri) sulla riga fotografata e li rilegge: se il database non ha preso proprio quei valori si ferma.
function Set-FixtureRow($e, $values) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $set = @()
    foreach ($k in $values.Keys) {
        if ($script:FixtureColumns[$e.Table] -notcontains $k) { throw ('LAB_SET_UNKNOWN_COLUMN ' + $k) }
        $set += ($k + " = '" + ([decimal]$values[$k]).ToString($inv) + "'")
    }
    $assign = $set -join ', '
    $where = Get-FixtureWhere $e
    $null = Invoke-SqlChecked ("UPDATE $($e.Table) SET $assign WHERE $where AND @@server_uuid = '$($script:FixtureLabUuid)';") -Write
    if ((Get-SqlCheckedScalar ("SELECT COUNT(*) AS ksval FROM $($e.Table) WHERE $where AND " + (Get-FixtureEqualSql $assign) + ';')) -ne '1') { throw ('LAB_SET_FAILED ' + $e.Table + ' ' + $e.Article) }
}
function Set-StockRow($e, $values) { Set-FixtureRow $e $values }
function Set-Visits($e, [int]$value) { Set-FixtureRow $e ([ordered]@{ visite = $value }) }

# Rimette tutte le righe fotografate; vero solo se ognuna e identica alla fotografia. Il diario sparisce solo in quel caso.
function Restore-LabFixture($fx) {
    $ok = Restore-FixtureEntries $fx
    if ($ok -and [IO.File]::Exists($script:FixtureJournal)) { Remove-Item -LiteralPath $script:FixtureJournal -Force }
    return $ok
}

# Righe di prova nella wishlist con la guardia del LAB su tutte (tabella derivata, una sola condizione).
function Get-WishlistInsertSql([int]$userId, [int[]]$articleIds) {
    $rows = @(); $first = $true
    foreach ($a in $articleIds) { if ($first) { $rows += "SELECT $userId AS u, $a AS a"; $first = $false } else { $rows += "SELECT $userId, $a" } }
    return ("INSERT INTO wishlist (id_utente, id_articolo) SELECT x.u, x.a FROM (" + ($rows -join ' UNION ALL ') + ") x WHERE @@server_uuid = '$($script:FixtureLabUuid)';")
}
# Toglie soltanto le righe nuove (id oltre il massimo letto prima) di quell'utente e di quegli articoli; vero se non ne resta nessuna.
function Remove-WishlistTestRows([int]$userId, [int]$maxBefore, [int[]]$articleIds) {
    $list = ($articleIds | ForEach-Object { [string]$_ }) -join ','
    $where = "id_wishlist > $maxBefore AND id_utente = $userId AND id_articolo IN ($list)"
    try {
        $null = Invoke-SqlChecked ("DELETE FROM wishlist WHERE $where AND @@server_uuid = '$($script:FixtureLabUuid)';") -Write
        return ((Get-SqlCheckedScalar "SELECT COUNT(*) AS ksval FROM wishlist WHERE $where;") -eq '0')
    } catch { return $false }
}
