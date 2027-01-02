[CmdletBinding()]
param([switch]$Mutants, [string]$MutantFilter = '', [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# TAGLIE-COLORI-SITO-1A. Con taglie e colori accesi (aziende.TC=1) un articolo con varianti si compra solo dopo aver scelto la
# variante nella scheda: catalogo, scheda, carrello (POST diretto e asincrono), wishlist. Un articolo senza varianti resta com'era.
# Sito LAB (https, 127.0.0.1, porta 18843), database di prova: cinque articoli clonati (codici KSTCS1A-), tolti alla fine.
# A = M/Rosso 0, L/Rosso 5, M/Blu 3; B = M/Rosso 4, L/Rosso 2 e una riga senza variante con 6; C = senza varianti 5;
# D = una sola variante M/Rosso 4; E = due varianti a 0. Mutazioni (-Mutants) sui file della copia LAB, rimessi. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$script:fail = 0; $script:checks = 0
$script:quiet = $false; $script:failed = @()
function Assert-That([string]$id, [bool]$ok, [string]$text) { if ($script:quiet) { if (-not $ok) { $script:failed += $id }; return }; $script:checks++; if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) } }

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
. (Join-Path $PSScriptRoot 'KeepStoreLabVariantFixture.ps1')

function Get-Tags([string]$html, [string]$pattern) { return @([regex]::Matches($html, $pattern) | ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Value) }) }
# card del catalogo di un articolo: dal suo <article> al successivo
function Get-Card([string]$html, [string]$name) {
    foreach ($m in [regex]::Matches($html, '(?s)<article class="card-product.*?</article>')) { if ($m.Value.Contains($name)) { return $m.Value } }
    return ''
}
function Test-DirectBuy([string]$html, [int]$id) { return (@(Get-Tags $html 'value="[^"]*operation=cart-add[^"]*"' | Where-Object { $_ -match ('\bid=' + $id + '&') }).Count -gt 0) }
function Get-MainButton([string]$html) { $m = [regex]::Match($html, '(?s)<(button|a)\b[^>]*id="MainContent_btnAddToCart".*?</\1>'); if ($m.Success) { return [Net.WebUtility]::HtmlDecode($m.Value) }; return '' }
function Get-VariantMenu([string]$html) { $m = [regex]::Match($html, '(?s)<select\b[^>]*ddlTc.*?</select>'); if ($m.Success) { return [Net.WebUtility]::HtmlDecode($m.Value) }; return '' }
function New-CartBody([string]$pageHtml, [int]$id, [int]$tc, [string]$tokenPattern = 'name="csrfToken"[^>]*value="([^"]*)"') {
    $tok = [regex]::Match($pageHtml, $tokenPattern)
    $f = Join-Path $tmp ('c' + [Guid]::NewGuid().ToString('N') + '.txt')
    # $id negativo: togli la riga del carrello con quell'identificativo
    $what = if ($id -lt 0) { '&operation=cart-remove-row&rowId=' + (-$id) } else { '&operation=cart-add&id=' + $id + '&tcid=' + $tc + '&qty=1' }
    [IO.File]::WriteAllText($f, ('csrfToken=' + [Uri]::EscapeDataString([Net.WebUtility]::HtmlDecode($tok.Groups[1].Value)) + $what + '&requestId=' + [Guid]::NewGuid().ToString('N')), $utf8)
    return $f
}

# Invio come un browser (Sec-Fetch-Mode: navigate) da una pagina del sito
function Send-Cart([string]$path, [string]$jar, [string]$bodyFile, [string]$referer, [string]$mode = 'navigate') {
    $hdr = Join-Path $tmp ('sh' + [Guid]::NewGuid().ToString('N')); $out = $hdr + '.txt'
    $code = & curl.exe --noproxy '*' -s --max-time 120 --resolve 'www.taikun.it:18843:127.0.0.1' -b $jar -c $jar -D $hdr -o $out -w '%{http_code}' -H ('Origin: ' + $base) -H ('Referer: ' + $base + $referer) -H ('Sec-Fetch-Mode: ' + $mode) -H $(if ($mode -eq 'cors') { 'X-Requested-With: XMLHttpRequest' } else { 'Accept: text/html' }) -H 'Sec-Fetch-Site: same-origin' --data ('@' + $bodyFile) ($base + $path)
    $loc = [regex]::Match([IO.File]::ReadAllText($hdr), '(?im)^Location:\s*(\S+)')
    return [pscustomobject]@{ Status = [int]$code; Location = $loc.Groups[1].Value; Body = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) }
}

function Invoke-Scenario($m) {
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt')
    $cat = (Invoke-Http '/articoli.aspx?q=provataglie' $jar).Body
    $choose = 'Scegli taglia e colore'
    foreach ($k in 'A', 'B', 'D') {
        $card = Get-Card $cat ('Maglia provataglie ' + $k)
        Assert-That ('T1' + $k) ($card -ne '' -and -not (Test-DirectBuy $card $m[$k]) -and $card.Contains($choose) -and -not $card.Contains('Non disponibile')) ('catalogo: ' + $k + ' invita a scegliere, nessun acquisto diretto')
    }
    $card = Get-Card $cat 'Maglia provataglie E'
    Assert-That 'T1E' ($card.Contains('Non disponibile') -and -not (Test-DirectBuy $card $m['E'])) 'catalogo: tutte le varianti esaurite = non disponibile'
    $card = Get-Card $cat 'Maglia provataglie C'
    Assert-That 'T1C' ((Test-DirectBuy $card $m['C']) -and -not $card.Contains($choose)) 'catalogo: senza varianti si compra come prima'

    $a = (Invoke-Http ('/articolo.aspx?id=' + $m['A']) $jar).Body
    $menu = Get-VariantMenu $a; $btn = Get-MainButton $a
    $sel = [regex]::Match($menu, '<option[^>]*selected[^>]*value="([^"]*)"[^>]*>([^<]*)<')
    Assert-That 'T2' ($sel.Success -and $sel.Groups[1].Value -eq '' -and $sel.Groups[2].Value -match $choose) 'scheda: nessuna variante preselezionata'
    Assert-That 'T3' ($btn -ne '' -and $btn -notmatch 'ksCartAction' -and $btn.Contains($choose)) 'scheda: senza scelta non si aggiunge al carrello'
    Assert-That 'T4' ($menu -match '(?i)esaurit' -and $menu -notmatch 'KSTCS1A') 'scheda: esaurite indicate, nessun codice a barre nel menu'
    $b = Get-MainButton (Invoke-Http ('/articolo.aspx?id=' + $m['A'] + '&TCid=' + $m['A2']) $jar).Body
    Assert-That 'T5' ($b -match 'ksCartAction' -and $b -match ("data-ks-tcid='" + $m['A2'] + "'")) 'scheda: variante scelta = acquistabile'
    $bb = (Invoke-Http ('/articolo.aspx?id=' + $m['B'] + '&TCid=-1') $jar).Body
    Assert-That 'T6' ((Get-MainButton $bb) -notmatch 'ksCartAction') 'scheda: TCid=-1 su un articolo con varianti non e una scelta'
    $d = (Invoke-Http ('/articolo.aspx?id=' + $m['D']) $jar).Body
    Assert-That 'T7' ((Get-MainButton $d) -match ("data-ks-tcid='" + $m['D1'] + "'") -and $d -match '(?s)product-color.{0,400}Taglia M') 'scheda: variante unica gia scelta e scritta'
    $c = (Invoke-Http ('/articolo.aspx?id=' + $m['C']) $jar).Body
    Assert-That 'T8' ((Get-MainButton $c) -match "data-ks-tcid='-1'" -and (Get-VariantMenu $c) -eq '' -and -not $c.Contains('id="MainContent_pnlVariants"')) 'scheda: senza varianti come prima'

    $r = Send-Cart '/cart_add.aspx' $jar (New-CartBody $c $m['B'] -1) ('/articolo.aspx?id=' + $m['C'])
    Assert-That 'T9' ($r.Status -eq 303 -and $r.Location -match ('articolo\.aspx\?id=' + $m['B'] + '&')) ('carrello: articolo con varianti senza variante rifiutato (' + $r.Location + ')')
    $r = Send-Cart '/catalog_cart_async.aspx' $jar (New-CartBody $cat $m['B'] -1 'data-ks-async-cart-token="([^"]*)"') '/articoli.aspx?q=provataglie' 'cors'
    Assert-That 'T10' ($r.Status -eq 422 -and $r.Body -match ('articolo\.aspx\?id=' + $m['B'])) 'carrello asincrono: rifiutato con l''indirizzo della scheda'
    $r = Send-Cart '/cart_add.aspx' $jar (New-CartBody $c $m['A'] $m['A2']) ('/articolo.aspx?id=' + $m['C'])
    $null = Send-Cart '/cart_add.aspx' $jar (New-CartBody $c $m['C'] -1) ('/articolo.aspx?id=' + $m['C'])
    Assert-That 'T11' ((Get-Scalar ('SELECT GROUP_CONCAT(CONCAT(ArticoliId,":",TCId) ORDER BY ArticoliId) AS ksval FROM carrello WHERE ArticoliId IN (' + $m['A'] + ',' + $m['B'] + ',' + $m['C'] + ');')) -eq ('' + $m['A'] + ':' + $m['A2'] + ',' + $m['C'] + ':-1')) 'carrello: nessuna riga per il rifiutato; variante scelta e articolo senza varianti aggiunti'

    # Riga vecchia senza variante (carrello salvato prima di accendere taglie e colori): bloccata con il perche, resiste all'accesso, si toglie.
    $rowId = Get-SqlValue (Invoke-Sql ('SET @r=(SELECT MAX(ID) FROM carrello WHERE ArticoliId=' + $m['C'] + '); UPDATE carrello SET ArticoliId=' + $m['B'] + ', TCId=-1 WHERE ID=@r AND ' + $LAB + '; SELECT @r AS ksval;') -Write)
    $cart = [Net.WebUtility]::HtmlDecode((Invoke-Http '/carrello.aspx' $jar).Body)
    Assert-That 'T14' ($cart.Contains('manca la taglia o il colore')) 'carrello: riga senza variante bloccata con la spiegazione'
    $null = Invoke-Login $jar $false
    $page = (Invoke-Http '/carrello.aspx' $jar).Body
    $state = Get-Scalar ('SELECT GROUP_CONCAT(CONCAT(LoginId,":",ArticoliId,":",TCId) ORDER BY ArticoliId) AS ksval FROM carrello WHERE ArticoliId IN (' + $m['A'] + ',' + $m['B'] + ');')
    Assert-That 'T15' ($state -eq ('2154:' + $m['A'] + ':' + $m['A2'] + ',2154:' + $m['B'] + ':-1') -and [Net.WebUtility]::HtmlDecode($page).Contains('manca la taglia o il colore')) ('accesso: il carrello passa intero al cliente, la riga resta da correggere (' + $state + ')')
    $r = Send-Cart '/cart_add.aspx' $jar (New-CartBody $page (-[int]$rowId) 0) '/carrello.aspx'
    $cart = [Net.WebUtility]::HtmlDecode((Invoke-Http '/carrello.aspx' $jar).Body)
    Assert-That 'T16' (-not $cart.Contains('manca la taglia o il colore') -and $cart.Contains('provataglie A') -and -not $cart.Contains('Rimuovi Maglia provataglie B')) 'carrello: tolta la riga, si prosegue'

    $w = (Invoke-Http '/wishlist.aspx' $jar).Body
    $rows = @{}; foreach ($part in ($w -split 'class="ks-wl-row"')) { foreach ($k in 'A', 'B', 'C', 'E') { if (-not $rows.ContainsKey($k) -and $part.Contains('provataglie ' + $k)) { $rows[$k] = $part } } }
    $okW = $true; foreach ($k in 'A', 'B') { if (-not $rows.ContainsKey($k) -or -not $rows[$k].Contains($choose) -or $rows[$k] -match 'type="image"' -or $rows[$k].Contains('Prezzo su richiesta') -or $rows[$k].Contains('Non disponibile')) { $okW = $false } }
    Assert-That 'T12' $okW 'wishlist: articoli con varianti disponibili, con prezzo e invito a scegliere'
    Assert-That 'T13' ($rows.ContainsKey('E') -and $rows['E'].Contains('Non disponibile') -and $rows['C'] -match 'type="image"' -and -not $rows['C'].Contains($choose)) 'wishlist: esaurito non disponibile, senza varianti come prima'
}

# VARIANT-CHOICE-LIVE-1A. Il cliente entra con taglie e colori spenti; poi si accendono dal gestionale (qui: SQL). La sua sessione
# conserva il valore vecchio: carrello e pagine devono comunque seguire il database. Alla fine il valore torna acceso.
function Set-Tc([int]$value) { $null = Invoke-Sql ('UPDATE aziende SET TC=' + $value + ' WHERE id=1 AND ' + $LAB + ';') -Write }
function Invoke-StaleScenario($m) {
    $choose = 'Scegli taglia e colore'
    Set-Tc 0; Start-Sleep -Seconds 11
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt')
    $cat = (Invoke-Http '/articoli.aspx?q=provataglie' $jar).Body
    $c = (Invoke-Http ('/articolo.aspx?id=' + $m['C']) $jar).Body
    Assert-That 'S0' (-not (Get-Card $cat 'Maglia provataglie B').Contains($choose)) 'partenza: sessione aperta con taglie e colori spenti'
    Set-Tc 1
    $r = Send-Cart '/cart_add.aspx' $jar (New-CartBody $c $m['B'] -1) ('/articolo.aspx?id=' + $m['C'])
    Assert-That 'S1' ($r.Status -eq 303 -and $r.Location -match ('articolo\.aspx\?id=' + $m['B'] + '&')) ('sessione vecchia: il carrello rilegge il database e rifiuta (' + $r.Location + ')')
    $bb = Get-MainButton (Invoke-Http ('/articolo.aspx?id=' + $m['B']) $jar).Body
    Assert-That 'S2' ($bb -ne '' -and $bb -notmatch 'ksCartAction' -and $bb.Contains($choose)) 'sessione vecchia: dopo il rifiuto la scheda invita subito a scegliere'
    $r = Send-Cart '/catalog_cart_async.aspx' $jar (New-CartBody $cat $m['B'] -1 'data-ks-async-cart-token="([^"]*)"') '/articoli.aspx?q=provataglie' 'cors'
    Assert-That 'S3' ($r.Status -eq 422 -and $r.Body -match ('articolo\.aspx\?id=' + $m['B'])) 'sessione vecchia: carrello asincrono rifiutato con l''indirizzo della scheda'
    Assert-That 'S4' ((Get-Scalar ('SELECT COUNT(*) AS ksval FROM carrello WHERE ArticoliId=' + $m['B'] + ';')) -eq '0') 'sessione vecchia: nessuna riga senza variante nel carrello'
    $null = Send-Cart '/cart_add.aspx' $jar (New-CartBody $c $m['C'] -1) ('/articolo.aspx?id=' + $m['C'])
    $null = Invoke-Sql ('SET @r=(SELECT MAX(ID) FROM carrello WHERE ArticoliId=' + $m['C'] + '); UPDATE carrello SET ArticoliId=' + $m['B'] + ', TCId=-1 WHERE ID=@r AND ' + $LAB + ';') -Write
    $cart = [Net.WebUtility]::HtmlDecode((Invoke-Http '/carrello.aspx' $jar).Body)
    Assert-That 'S5' ($cart.Contains('manca la taglia o il colore')) 'sessione vecchia: riga senza variante bloccata nel carrello (stesso controllo dell''ordine)'
    $null = Invoke-Sql ('DELETE FROM carrello WHERE ArticoliId=' + $m['B'] + ' AND ' + $LAB + ';') -Write
    Set-Tc 0
    $null = Send-Cart '/cart_add.aspx' $jar (New-CartBody $c $m['B'] -1) ('/articolo.aspx?id=' + $m['C'])
    Assert-That 'S6' ((Get-Scalar ('SELECT COUNT(*) AS ksval FROM carrello WHERE ArticoliId=' + $m['B'] + ' AND TCId=-1;')) -eq '1') 'spento dal gestionale: il carrello segue subito e accetta la riga senza variante'
    $null = Invoke-Sql ('DELETE FROM carrello WHERE ArticoliId=' + $m['B'] + ' AND ' + $LAB + ';') -Write
    Set-Tc 1
}

$files = @('App_Code\KeepStoreVariantChoice.vb', 'App_Code\CartPriceRevalidationHelper.vb', 'articoli.aspx.vb', 'articolo.aspx.vb', 'wishlist.aspx.vb')
$mutantTable = [ordered]@{
    GuardiaTolta         = @{ File = 'App_Code\CartPriceRevalidationHelper.vb'; Red = 'T9'; Old = 'If requireVariantChoice AndAlso Not KeepStoreVariantChoice.SelectionAllowed('; New = 'If False AndAlso Not KeepStoreVariantChoice.SelectionAllowed(' }
    GuardiaNellaFusione  = @{ File = 'App_Code\CartPriceRevalidationHelper.vb'; Red = 'T15'; Old = 'listino, lockRows, propagateTransactionTransientErrors, enforceLineQuantityRule)'; New = 'listino, lockRows, propagateTransactionTransientErrors, True)' }
    RangoDiPrima         = @{ File = 'articoli.aspx.vb'; Red = 'T1A'; Old = 'If Not IsTcEnabled() Then Return rankSql'; New = 'If True Then Return rankSql' }
    SchedaPreseleziona   = @{ File = 'articolo.aspx.vb'; Red = 'T3'; Old = 'If _variantOptions.Count = 1 Then
            _tcid'; New = 'If _variantOptions.Count >= 1 Then
            _tcid' }
    CarrelloSullaSessione = @{ File = 'App_Code\KeepStoreVariantChoice.vb'; Red = 'S1'; Old = 'If Not EnabledLive(ctx) Then Return True'; New = 'If Not SessionValue(ctx) Then Return True' }
    PagineSullaSessione  = @{ File = 'App_Code\KeepStoreVariantChoice.vb'; Red = 'S2'; Old = 'Dim remembered As Object = If(key.Length = 0, Nothing, HttpRuntime.Cache(key))'; New = 'Dim remembered As Object = SessionValue(ctx)' }
    MemoriaNonRiscritta  = @{ File = 'App_Code\KeepStoreVariantChoice.vb'; Red = 'S2'; Old = 'Remember(SharedKey(ctx), value)'; New = 'Remember(String.Empty, value)' }
    WishlistRigaVecchia  = @{ File = 'wishlist.aspx.vb'; Red = 'T12'; Old = 'If KeepStoreVariantChoice.Enabled(HttpContext.Current) Then'; New = 'If False Then' }
}
$siteBytes = @{}; foreach ($f in $files) { $siteBytes[$f] = [IO.File]::ReadAllBytes((Join-Path $SitePath $f)) }
$null = Remove-VariantFixture
try {
    $map = New-VariantFixture
    Start-Sleep -Seconds 11
    Invoke-Scenario $map
    Invoke-StaleScenario $map
    if ($Mutants) {
        foreach ($name in $mutantTable.Keys) {
            if ($MutantFilter -ne '' -and $name -notmatch $MutantFilter) { continue }
            $mu = $mutantTable[$name]; $path = Join-Path $SitePath $mu.File
            $src = $utf8.GetString($siteBytes[$mu.File])
            if (($src.Split([string[]]@($mu.Old), [StringSplitOptions]::None).Count - 1) -ne 1) { Write-Host ('MUTANTE NON APPLICABILE ' + $name); $script:fail++; continue }
            [IO.File]::WriteAllText($path, $src.Replace($mu.Old, $mu.New), $utf8)
            # stato di partenza: nessuna riga di prova nel carrello, fatture e ordini mai toccati
            $null = Invoke-Sql ("DELETE FROM carrello WHERE ArticoliId IN (SELECT id FROM articoli WHERE Codice LIKE '" + $MARK + "%') AND " + $LAB + ';') -Write
            $script:quiet = $true; $script:failed = @()
            try { Invoke-Scenario $map; Invoke-StaleScenario $map } catch { $script:failed += 'ERRORE' }
            $script:quiet = $false
            [IO.File]::WriteAllBytes($path, $siteBytes[$mu.File])
            Assert-That ('M:' + $name) ($script:failed -contains $mu.Red -and $script:failed -notcontains 'ERRORE') ('mutazione vista da ' + $mu.Red + ' (rossi: ' + ($script:failed -join ' ') + ')')
        }
    }
} catch { Write-Host ('ERRORE ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace); $script:fail++ } finally {
    foreach ($f in $files) { [IO.File]::WriteAllBytes((Join-Path $SitePath $f), $siteBytes[$f]) }
    Assert-That 'R0' (Remove-VariantFixture) 'dati di prova tolti e TC rimesso a 0'
    Close-LabSite
}
Write-Host ('CHECKS=' + $script:checks + ' FAILURES=' + $script:fail)
if ($script:fail) { Write-Host 'VARIANT_PURCHASE_FAIL'; exit 1 }
Write-Host 'VARIANT_PURCHASE_PASS'
