[CmdletBinding()]
param([switch]$Mutants, [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site')

# CART-ADD-FETCH-HEADER-1A. Un browser che non invia Sec-Fetch-Mode (Safari non recenti) aggiungeva l'articolo ma vedeva la
# pagina d'errore: Convert.ToString di un'intestazione assente e Nothing e .Trim() andava in errore dopo la scrittura.
# CART-ADD-MISSING-OPERATION-1A: stessa causa alla riga 48, ksCartAction senza operation (casi OPERAZIONE): rifiutata, il
# carrello non cambia.
# Assenza = navigazione normale: 303 verso la pagina di partenza con il messaggio, come con navigate; con cors nessun messaggio.
# Sito LAB (https, 127.0.0.1, porta 18843): un carrello anonimo per caso, svuotato alla fine. Il test mette nel LAB il
# cart_add.aspx.vb della copia di lavoro (e le mutazioni, con -Mutants) e alla fine rimette quello trovato, byte per byte.
# Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)
$script:fail = 0; $script:checks = 0; $script:quiet = $false; $script:failed = @(); $script:jars = @(); $script:touched = $false
function Assert-That([string]$id, [bool]$ok, [string]$text) {
    if ($script:quiet) { if (-not $ok) { $script:failed += $id }; return }
    $script:checks++
    if ($ok) { Write-Host ('OK   ' + $id + ' ' + $text) } else { $script:fail++; Write-Host ('FAIL ' + $id + ' ' + $text) }
}

. (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
if (-not (Enter-LabSiteTest -OwnFiles @('cart_add.aspx.vb') -SiteRoot $SitePath)) { exit 1 }
. (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')

$catalog = '/articoli.aspx'
$agrave = [string][char]0x00E0
$titleAdded = 'Prodotto aggiunto al carrello'; $titleUpdated = 'Quantit' + $agrave + ' aggiornata'; $titleUnchanged = 'Gi' + $agrave + ' nel carrello'
# $mode vuoto = intestazione non inviata
function Send-Request([string]$path, [string]$jar, [string]$body, [string]$mode, [string]$site = 'same-origin') {
    $id = [Guid]::NewGuid().ToString('N'); $hdr = Join-Path $tmp ('h' + $id); $out = Join-Path $tmp ('b' + $id)
    $a = @('--noproxy', '*', '-s', '--max-time', '120', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-b', $jar, '-c', $jar, '-D', $hdr, '-o', $out, '-w', '%{http_code}|%{remote_ip}', '-H', ('Referer: ' + $base + $catalog))
    if ($mode -ne '') { $a += @('-H', ('Sec-Fetch-Mode: ' + $mode)) }
    if ($site -ne '') { $a += @('-H', ('Sec-Fetch-Site: ' + $site)) }
    if ($body -ne '') {
        $f = Join-Path $tmp ('f' + $id); [IO.File]::WriteAllText($f, $body, $utf8)
        $a += @('-H', ('Origin: ' + $base), '--data', ('@' + $f))
    }
    $w = ((& curl.exe @a ($base + $path)) -join '').Split('|')
    if ($w.Count -lt 2 -or $w[1] -ne '127.0.0.1') { throw 'NOT_LOOPBACK' }
    $loc = [regex]::Match([IO.File]::ReadAllText($hdr), '(?im)^Location:\s*(\S+)').Groups[1].Value
    $retry = [IO.File]::ReadAllText($hdr) -match '(?im)^Retry-After:'
    return [pscustomobject]@{ Status = [int]$w[0]; Location = $loc; Retry = $retry; Body = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) }
}
# Ritorno buono: 303 esattamente verso la pagina di partenza (gli errori portano a carrello.aspx o alla scheda, o hanno Retry-After).
function Test-Back($r) { return ($r.Status -eq 303 -and $r.Location -eq $catalog -and -not $r.Retry) }
# Messaggio del carrello nella pagina successiva: 'titolo|pezzi', vuoto se non c'e.
function Get-Message([string]$jar) {
    $h = (Send-Request $catalog $jar '' 'navigate').Body
    if (-not $h.Contains('id="pnlCartFeedbackToast"')) { return '' }
    $t = [regex]::Match($h, '(?s)class="ks-cart-feedback-toast__title"[^>]*>(.*?)<').Groups[1].Value
    $q = [regex]::Match($h, '(?s)class="ks-cart-feedback-toast__state"[^>]*>(.*?)</').Groups[1].Value
    return ([Net.WebUtility]::HtmlDecode($t).Trim() + '|' + [regex]::Match([Net.WebUtility]::HtmlDecode($q), '\d+(?= pz)').Value)
}
function New-Body([string]$token, [string]$fields, [string]$requestId) { return ('csrfToken=' + [Uri]::EscapeDataString($token) + $fields + '&requestId=' + $requestId) }
function Get-Token([string]$html) { return [Net.WebUtility]::HtmlDecode([regex]::Match($html, 'name="csrfToken"[^>]*value="([^"]*)"').Groups[1].Value) }
function Get-Qty([string]$jar, [int]$id) {
    $r = Send-Request '/cart_state_async.aspx' $jar '' 'cors'
    if ($r.Status -ne 200) { return -1 }
    $q = 0; foreach ($i in @(($r.Body | ConvertFrom-Json).cart.items)) { if ($null -ne $i -and [int]$i.id -eq $id -and [int]$i.tcid -eq -1) { $q += [int]$i.qty } }
    return $q
}

function Invoke-Case([string]$name, [string]$mode, [bool]$message) {
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt'); $script:jars += $jar
    # un browser vecchio non invia nessuna intestazione Sec-Fetch
    $site = if ($mode -eq '') { '' } else { 'same-origin' }
    $page = (Send-Request $catalog $jar '' $mode $site).Body
    $token = Get-Token $page
    $id = 0; $action = ''
    foreach ($m in [regex]::Matches($page, 'value="([^"]*operation=cart-add[^"]*)"')) {
        $v = [Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
        if ($v -match '(?:^|&)tcid=-1(?:&|$)' -and $v -match '(?:^|&)id=(\d+)') { $id = [int]$Matches[1]; $action = $v; break }
    }
    if ($id -le 0 -or $token -eq '') { throw 'NESSUN_ARTICOLO_ACQUISTABILE_IN_CATALOGO' }

    # il pulsante vero del catalogo: ksCartAction con il suo requestId
    $body = 'csrfToken=' + [Uri]::EscapeDataString($token) + '&ksCartAction=' + [Uri]::EscapeDataString($action)
    $r = Send-Request '/cart_add.aspx' $jar $body $mode $site
    Assert-That ($name + '1') (Test-Back $r) ('aggiunta: ritorno alla pagina di partenza (' + $r.Status + ' ' + $r.Location + ')')
    $q = Get-Qty $jar $id
    Assert-That ($name + '2') ($q -eq 1) ('aggiunta: un pezzo nel carrello (' + $q + ')')
    $expect = if ($message) { $titleAdded + '|1' } else { '' }
    $got = Get-Message $jar
    Assert-That ($name + '3') ($got -eq $expect -and (Get-Message $jar) -eq '') ('messaggio: atteso [' + $expect + '] una volta sola, letto [' + $got + ']')

    $r = Send-Request '/cart_add.aspx' $jar $body $mode $site
    $q = Get-Qty $jar $id
    Assert-That ($name + '4') ((Test-Back $r) -and $q -eq 1) ('stessa richiesta ripetuta: nessuna doppia aggiunta (' + $r.Status + ' ' + $r.Location + ', ' + $q + ' pz)')

    $n = 5
    foreach ($step in @(@(3, $titleAdded), @(2, $titleUpdated), @(2, $titleUnchanged))) {
        $r = Send-Request '/cart_add.aspx' $jar (New-Body $token ('&operation=cart-set&id=' + $id + '&tcid=-1&qtyField=ksqty&ksqty=' + $step[0]) ([Guid]::NewGuid().ToString('N'))) $mode $site
        $q = Get-Qty $jar $id; $got = Get-Message $jar
        $expect = if ($message) { $step[1] + '|' + $step[0] } else { '' }
        Assert-That ($name + $n) ((Test-Back $r) -and $q -eq $step[0] -and $got -eq $expect) ('quantita impostata a ' + $step[0] + ' (' + $r.Status + ' ' + $r.Location + ', ' + $q + ' pz, [' + $got + '])')
        $n++
    }
}
# ksCartAction senza operation: prima errore del server, ora rifiuto controllato e carrello invariato (non diventa un'aggiunta:
# i campi potrebbero essere di un altro comando). Senza ksCartAction l'operazione vuota resta cart-add.
function Invoke-MissingOperation {
    $jar = Join-Path $tmp ('jar' + [Guid]::NewGuid().ToString('N') + '.txt'); $script:jars += $jar
    $page = (Send-Request $catalog $jar '' 'navigate').Body; $token = Get-Token $page
    $id = 0
    foreach ($m in [regex]::Matches($page, 'value="([^"]*operation=cart-add[^"]*)"')) {
        $v = [Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
        if ($v -match '(?:^|&)tcid=-1(?:&|$)' -and $v -match '(?:^|&)id=(\d+)') { $id = [int]$Matches[1]; break }
    }
    if ($id -le 0) { throw 'NESSUN_ARTICOLO_ACQUISTABILE_IN_CATALOGO' }
    $item = 'id=' + $id + '&tcid=-1'
    $r = Send-Request '/cart_add.aspx' $jar (New-Body $token ('&' + $item + '&qty=1') ([Guid]::NewGuid().ToString('N'))) 'navigate'
    $q = Get-Qty $jar $id; $got = Get-Message $jar
    Assert-That 'OPERAZIONE1' ((Test-Back $r) -and $q -eq 1 -and $got -eq ($titleAdded + '|1')) ('campi diretti senza operation: aggiunta come sempre (' + $r.Status + ' ' + $r.Location + ', ' + $q + ' pz, [' + $got + '])')
    $rid = '&requestId='
    $cases = @(
        @('OPERAZIONE2', ($item + '&qty=1'), '', 'azione senza operation e senza requestId'),
        @('OPERAZIONE3', ($item + '&qty=1' + $rid + [Guid]::NewGuid().ToString('N')), '', 'azione senza operation'),
        @('OPERAZIONE4', ($item + '&qtyField=qty' + $rid + [Guid]::NewGuid().ToString('N')), '&qty=3', 'azione di quantita senza operation'),
        @('OPERAZIONE5', ($item + '&qty=1&operation=altro' + $rid + [Guid]::NewGuid().ToString('N')), '', 'operation sconosciuta')
    )
    foreach ($c in $cases) {
        $r = Send-Request '/cart_add.aspx' $jar ('csrfToken=' + [Uri]::EscapeDataString($token) + '&ksCartAction=' + [Uri]::EscapeDataString($c[1]) + $c[2]) 'navigate'
        $q = Get-Qty $jar $id; $got = Get-Message $jar
        # il rifiuto lascia il suo messaggio nella pagina del carrello
        $told = [Net.WebUtility]::HtmlDecode((Send-Request '/carrello.aspx' $jar '' 'navigate').Body).Contains('possibile aggiornare il carrello. Riprova')
        Assert-That $c[0] ((Test-Back $r) -and $q -eq 1 -and $got -eq '' -and $told) ($c[3] + ': rifiutata, carrello invariato (' + $r.Status + ' ' + $r.Location + ', ' + $q + ' pz, [' + $got + '], messaggio ' + $told + ')')
    }
}
function Invoke-Scenario {
    Invoke-Case 'ASSENTE' '' $true
    Invoke-Case 'NAVIGATE' 'navigate' $true
    Invoke-Case 'CORS' 'cors' $false
    Invoke-MissingOperation
}
# Svuota i carrelli di prova dal sito stesso; vero solo se ogni carrello risulta vuoto.
function Clear-Carts {
    $ok = $true
    foreach ($jar in $script:jars) {
        if (-not (Test-Path -LiteralPath $jar)) { continue }
        $token = Get-Token (Send-Request $catalog $jar '' 'navigate').Body
        $null = Send-Request '/cart_add.aspx' $jar (New-Body $token '&operation=cart-clear' ([Guid]::NewGuid().ToString('N'))) 'navigate'
        $s = Send-Request '/cart_state_async.aspx' $jar '' 'cors'
        if ($s.Status -ne 200 -or [int]($s.Body | ConvertFrom-Json).cart.count -ne 0) { $ok = $false }
    }
    $script:jars = @()
    return $ok
}

$file = Join-Path $SitePath 'cart_add.aspx.vb'
$fixed = 'If(Request.Headers("Sec-Fetch-Mode"), String.Empty).Trim()'
$complete = "CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)`n        "
$next = 'If setAbsoluteQuantity Then CartMutationIdempotencyService.ClearProgressiveRequestIds('
$rule = 'Return mode = String.Empty OrElse String.Equals(mode, "navigate", StringComparison.OrdinalIgnoreCase)'
$operation = 'If(ReadActionValue(actionValues, "operation"), "missing").Trim()'
$default = 'If operation = String.Empty Then operation = "cart-add"'
# Red = il controllo che deve cadere; Only = gli unici che possono cadere (un guasto generale non promuove il mutante).
$mutantTable = [ordered]@{
    FormaDiPrima      = @{ Red = 'ASSENTE1'; Only = '^ASSENTE'; Old = $fixed; New = 'Convert.ToString(Request.Headers("Sec-Fetch-Mode")).Trim()' }
    AssenteComeScript = @{ Red = 'ASSENTE3'; Only = '^ASSENTE[3567]$'; Old = $rule; New = 'Return String.Equals(mode, "navigate", StringComparison.OrdinalIgnoreCase)' }
    SempreNavigazione = @{ Red = 'CORS3'; Only = '^CORS[3567]$'; Old = $rule; New = 'Return True' }
    OperazioneDiPrima = @{ Red = 'OPERAZIONE3'; Only = '^OPERAZIONE[234]$'; Old = $operation; New = 'ReadActionValue(actionValues, "operation").Trim()' }
    AssenteAggiunge   = @{ Red = 'OPERAZIONE4'; Only = '^OPERAZIONE[345]$'; Old = $operation; New = 'If(ReadActionValue(actionValues, "operation"), String.Empty).Trim()' }
    SenzaPredefinita  = @{ Red = 'OPERAZIONE1'; Only = '^OPERAZIONE'; Old = $default; New = '' }
    IntentoNonChiuso  = @{ Red = 'ASSENTE4'; Only = '^(ASSENTE|NAVIGATE|CORS)4$'; Old = $complete + $next; New = $next }
}
$labBytes = [IO.File]::ReadAllBytes($file)
$siteBytes = [IO.File]::ReadAllBytes((Join-Path $root 'cart_add.aspx.vb'))
try {
    if ([Convert]::ToBase64String($labBytes) -ne [Convert]::ToBase64String($siteBytes)) { $script:touched = $true; [IO.File]::WriteAllBytes($file, $siteBytes) }
    Invoke-Scenario
    # cart_state_async: l'assenza di Sec-Fetch-Site era gia trattata bene (String.Equals accetta Nothing); il rifiuto resta.
    $r = Send-Request '/cart_state_async.aspx' $script:jars[0] '' '' ''
    Assert-That 'STATO1' ($r.Status -eq 200) ('stato del carrello senza intestazioni Sec-Fetch (' + $r.Status + ')')
    $r = Send-Request '/cart_state_async.aspx' $script:jars[0] '' 'cors' 'cross-site'
    Assert-That 'STATO2' ($r.Status -eq 403) ('stato del carrello da un altro sito rifiutato (' + $r.Status + ')')
    if ($Mutants) {
        $source = $utf8.GetString($siteBytes); $crlf = $source.Contains("`r`n"); $source = $source.Replace("`r`n", "`n")
        foreach ($name in $mutantTable.Keys) {
            $mu = $mutantTable[$name]
            if (($source.Split([string[]]@($mu.Old), [StringSplitOptions]::None).Count - 1) -ne 1) { Write-Host ('MUTANTE NON APPLICABILE ' + $name); $script:fail++; continue }
            $text = $source.Replace($mu.Old, $mu.New); if ($crlf) { $text = $text.Replace("`n", "`r`n") }
            $script:touched = $true; [IO.File]::WriteAllText($file, $text, $utf8)
            $script:quiet = $true; $script:failed = @()
            try { Invoke-Scenario } catch { $script:failed += 'ERRORE' }
            $script:quiet = $false
            [IO.File]::WriteAllBytes($file, $siteBytes)
            $script:checks++
            if ($script:failed -contains $mu.Red -and @($script:failed | Where-Object { $_ -notmatch $mu.Only }).Count -eq 0) { Write-Host ('OK   MUTANTE ' + $name + ' preso da ' + (($script:failed | Select-Object -Unique) -join ' ')) }
            else { $script:fail++; Write-Host ('FAIL MUTANTE ' + $name + ' (' + ($script:failed -join ' ') + ')') }
        }
    }
} finally {
    $script:quiet = $false
    try { Assert-That 'PULIZIA' (Clear-Carts) 'carrelli di prova svuotati' }
    finally {
        if ($script:touched) { [IO.File]::WriteAllBytes($file, $labBytes) }
        Close-LabSite
    }
}
if ($script:fail -gt 0) { Write-Host ('CART_ADD_FETCH_HEADER_FAIL checks=' + $script:checks + ' failures=' + $script:fail); exit 1 }
Write-Host ('CART_ADD_FETCH_HEADER_PASS checks=' + $script:checks)
