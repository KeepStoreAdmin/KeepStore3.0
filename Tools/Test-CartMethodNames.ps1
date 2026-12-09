[CmdletBinding()]
param(
    # Prova nel browser sul sito del LAB: utente di prova collegato, descrizioni di un vettore e di un pagamento
    # cambiate per la durata della prova e rimesse alla fine (solo LAB).
    [switch]$Lab,
    [string]$LabArticle = '13473'
)

# CART-ARIA-ENCODE-1A - nome accessibile di vettori e pagamenti nel carrello codificato una sola volta (05/12/2026).
# Il radio ConwayControls.Web.RadioButton e un WebControl: codifica da solo gli attributi. Con aria-label='<%#: ... %>'
# la descrizione era codificata due volte (all&#39;indirizzo, citt&#224;). Binding grezzo nelle tre righe; il riepilogo
# della conferma resta con HtmlDecode (accetta anche il ViewState di una pagina aperta prima del rilascio: i pagamenti
# non vengono rilegati prima della conferma) e uscita con Server.HtmlEncode.
# Parte sorgente: binding, lettura del riepilogo, resa del controllo Conway in memoria, mutazioni. Parte -Lab: nomi
# dall'albero di accessibilita del browser e testo del riepilogo con apostrofo, accento, &, virgolette, < e >.
# Solo ASCII (PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $i = $text.IndexOf($old)
    if ($i -lt 0) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Substring(0, $i) + $new + $text.Substring($i + $old.Length)
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}
Add-Type -AssemblyName System.Web
# Testo di prova: apostrofo, accento, &, virgolette, < e > (la colonna e varchar(50)).
$sample = 'KS all''indirizzo citt' + [char]0x00E0 + ' & "co" <24h>'

# Radio Conway dei tre GridView: aria-label con binding grezzo, nessun <%#: su un attributo del controllo.
function Get-ConwayTags([string]$aspx) {
    return @([regex]::Matches($aspx, '(?is)<ccwc:radiobutton\b.*?(?:/>|</ccwc:radiobutton>)') | ForEach-Object { $_.Value })
}
function Test-Markup([string]$aspx) {
    $tags = Get-ConwayTags $aspx
    $withLabel = @($tags | Where-Object { $_ -match '(?i)\bid="(rbSpedizione|rbPagamento)"' })
    if ($withLabel.Count -ne 3) { return $false }
    $raw = "aria-label='<%# Eval(""Descrizione"") %>'"
    foreach ($t in $withLabel) {
        if (([regex]::Matches($t, [regex]::Escape($raw))).Count -ne 1) { return $false }
    }
    foreach ($t in $tags) { if ($t.Contains("aria-label='<%#:")) { return $false } }
    return $true
}
function Test-ConfirmRead([string]$vb) {
    $f = Get-Block $vb '    Private Function GetConfirmedMethodDescription(' "`n    End Function"
    return ($f -ne '' -and $f.Contains('Return HttpUtility.HtmlDecode(If(radio.Attributes("aria-label"), "")).Trim()'))
}
# Premessa sul controllo: valore grezzo -> attributo codificato una volta, che il browser riporta al testo.
function Test-ConwayRender {
    $asm = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes((Join-Path $repoRoot 'Bin\ConwayControls.dll')))
    $t = $asm.GetType('ConwayControls.Web.RadioButton')
    $rb = [Activator]::CreateInstance([type]$t); $rb.ID = 'rb'; $rb.GroupName = 'g'
    $rb.Attributes.Add('aria-label', $sample)
    $sw = New-Object IO.StringWriter; $w = New-Object System.Web.UI.HtmlTextWriter($sw)
    $rb.RenderControl($w)
    $m = [regex]::Match($sw.ToString(), 'aria-label="([^"]*)"')
    return ($m.Success -and [System.Web.HttpUtility]::HtmlDecode($m.Groups[1].Value) -ceq $sample)
}

$aspx = Read-Repo 'carrello.aspx'
$vb = Read-Repo 'carrello.aspx.vb'
Check (Test-Markup $aspx) 'S01 tre radio di vettori e pagamenti con aria-label grezzo, nessun <%#: sui radio Conway'
Check (Test-ConfirmRead $vb) 'S02 riepilogo della conferma: attributo riletto con HtmlDecode (vecchio e nuovo formato)'
Check (Test-ConwayRender) 'S03 premessa: il radio Conway codifica una volta il valore grezzo'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    $raw = "aria-label='<%# Eval(""Descrizione"") %>'"
    $enc = "aria-label='<%#: Eval(""Descrizione"") %>'"
    Detected (Test-Markup (Mutate $aspx $raw $enc 'M01')) 'M01 <%#: rimesso sul primo vettore (promo)'
    $iPay = $aspx.IndexOf('id="rbPagamento"')
    Detected (Test-Markup ($aspx.Substring(0, $iPay) + (Mutate $aspx.Substring($iPay) $raw $enc 'M02'))) 'M02 <%#: rimesso sul pagamento'
    Detected (Test-ConfirmRead (Mutate $vb 'Return HttpUtility.HtmlDecode(If(radio.Attributes("aria-label"), "")).Trim()' 'Return If(radio.Attributes("aria-label"), "").Trim()' 'M03')) 'M03 HtmlDecode tolto dal riepilogo'
    Detected (Test-Markup (Mutate $aspx $raw "aria-label='<%# Eval(""Informazioni"") %>'" 'M04')) 'M04 campo sbagliato su un vettore'
    $iStd = $aspx.IndexOf('id="rbSpedizione"')
    Detected (Test-Markup ($aspx.Substring(0, $iStd) + (Mutate $aspx.Substring($iStd) $raw $enc 'M05'))) 'M05 <%#: rimesso sul solo vettore ordinario'
}

if ($Lab) {
    $root = $repoRoot
    $utf8 = New-Object Text.UTF8Encoding($false)
    # LAB-PROVA-READERS-1A: lucchetto comune prima di ogni accesso al LAB, al browser o ai file del sito (anche chi entra come PROVA senza cambiarlo)
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest)) { exit 1 }
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteHttp.ps1')
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Check([bool]$condition, [string]$code) { if ($condition) { $script:passes++ } else { $script:failures.Add($code) } }
    function Hex([string]$s) { return '0x' + (([Text.Encoding]::UTF8.GetBytes($s) | ForEach-Object { $_.ToString('X2') }) -join '') }
    function Wait-Load($b) {
        for ($i = 0; $i -lt 60; $i++) { Start-Sleep -Milliseconds 250; try { if ([string](Invoke-KsJs $b 'document.readyState') -eq 'complete') { Start-Sleep -Milliseconds 800; return } } catch { } }
        throw 'TIMEOUT_LOAD'
    }
    function Enter-Lab($b) {
        Open-KsUrl $b ($base + '/login.aspx') 300 | Out-Null
        if ([bool](Invoke-KsJs $b '!!document.querySelector("#MainContent_tbPassword")')) {
            Set-KsValue $b '#MainContent_tbUsername' $testUser
            Set-KsValue $b '#MainContent_tbPassword' (Get-Secret)
            Invoke-KsClick $b '#MainContent_btnLogin'
            Wait-Load $b
        }
    }
    function Open-Step2($b) {
        Open-KsUrl $b ($base + '/carrello.aspx') 300 | Out-Null; Wait-Load $b
        if ([bool](Invoke-KsJs $b '!!document.querySelector("#MainContent_btCompleta")')) { Invoke-KsClick $b '#MainContent_btCompleta'; Start-Sleep -Milliseconds 1500; Wait-Load $b }
        if (-not [bool](Invoke-KsJs $b '!!document.querySelector("[id$=tbVettoriId]")')) { throw 'PAGINA_NON_VALIDA: passo spedizione e pagamento non raggiunto' }
    }
    # Nome calcolato dal browser per ogni radio di un gruppo (vettori o pagamenti: gli id delle due tabelle coincidono): valore -> nome.
    function Get-RadioNames($b, [string]$selector) {
        $doc = Invoke-KsCdp $b 'DOM.getDocument' @{ depth = 0 }
        $list = Invoke-KsCdp $b 'DOM.querySelectorAll' @{ nodeId = $doc['root']['nodeId']; selector = $selector }
        $out = @{}   # valore -> nomi di tutti i radio con quel valore (promo e ordinario possono averlo uguale)
        foreach ($id in $list['nodeIds']) {
            $attrs = (Invoke-KsCdp $b 'DOM.getAttributes' @{ nodeId = $id })['attributes']
            $val = ''; for ($k = 0; $k -lt $attrs.Count; $k += 2) { if ($attrs[$k] -eq 'value') { $val = [string]$attrs[$k + 1] } }
            $ax = Invoke-KsCdp $b 'Accessibility.getPartialAXTree' @{ nodeId = $id; fetchRelatives = $false }
            foreach ($n in $ax['nodes']) {
                if ($n.ContainsKey('role') -and [string]$n['role']['value'] -eq 'radio' -and $n.ContainsKey('name') -and $n['name'].ContainsKey('value')) { if (-not $out.ContainsKey($val)) { $out[$val] = New-Object System.Collections.Generic.List[string] }; $out[$val].Add([string]$n['name']['value']) }
            }
        }
        return $out
    }
    function Name-Of($names, [string]$key) { if ($names.ContainsKey($key)) { return (@($names[$key] | Sort-Object -Unique) -join ' | ') } else { return '(assente)' } }

    $company = Get-Scalar "SELECT id AS ksval FROM aziende WHERE LOWER(TRIM(COALESCE(url1,''))) LIKE '%www.taikun.it%' OR LOWER(TRIM(COALESCE(url2,''))) LIKE '%www.taikun.it%' ORDER BY id LIMIT 1;"
    Check ($company -match '^\d+$') 'L00 azienda dell''host nel database LAB'
    $restore = New-Object System.Collections.Generic.List[string]
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $null = Invoke-KsCdp $b 'Accessibility.enable' @{}
        Enter-Lab $b
        Check (([string](Invoke-KsJs $b 'location.pathname')) -notmatch 'login\.aspx') 'L01 utente di prova collegato'
        Open-KsUrl $b ($base + '/carrello.aspx') 300 | Out-Null; Wait-Load $b
        if (-not [bool](Invoke-KsJs $b '!!document.querySelector("#MainContent_btCompleta")')) {
            Open-KsUrl $b ($base + '/articolo.aspx?id=' + $LabArticle + '&TCid=-1') 300 | Out-Null; Wait-Load $b
            $r = [string](Invoke-KsJs $b "(function(){var b=document.getElementById('MainContent_btnAddToCart');if(!b)return 'nobutton';document.getElementById('MainContent_txtQty').value='1';b.click();return 'ok'})()")
            if ($r -ne 'ok') { throw ('PDP_NOT_PURCHASABLE ' + $LabArticle + ' ' + $r) }
            Start-Sleep -Seconds 2; Wait-Load $b
        }
        Open-Step2 $b
        $carrier = [string](Invoke-KsJs $b '(document.querySelector("[id$=tbVettoriId]")||{}).value||""')
        $payment = [string](Invoke-KsJs $b '(document.querySelector("[id$=tbPagamenti]")||{}).value||""')
        Check ($carrier -match '^\d+$' -and $payment -match '^\d+$') ('L02 vettore e pagamento scelti nella pagina: ' + $carrier + '/' + $payment)
        if ($carrier -match '^\d+$' -and $payment -match '^\d+$') {
            $oldCarrier = Get-Scalar "SELECT HEX(Descrizione) AS ksval FROM vettori WHERE id=$carrier AND AziendeId=$company;"
            $oldPayment = Get-Scalar "SELECT HEX(Descrizione) AS ksval FROM pagamentitipo WHERE id=$payment AND AziendeID=$company;"
            if ($oldCarrier -eq '' -or $oldPayment -eq '') { throw 'PAGINA_NON_VALIDA: descrizioni originali non lette' }
            $restore.Add("UPDATE vettori SET Descrizione=CONVERT(0x$oldCarrier USING utf8mb4) WHERE id=$carrier AND AziendeId=$company;")
            $restore.Add("UPDATE pagamentitipo SET Descrizione=CONVERT(0x$oldPayment USING utf8mb4) WHERE id=$payment AND AziendeID=$company;")
            $null = Invoke-Sql ("UPDATE vettori SET Descrizione=CONVERT(" + (Hex ($sample + ' V')) + " USING utf8mb4) WHERE id=$carrier AND AziendeId=$company;") -Write
            $null = Invoke-Sql ("UPDATE pagamentitipo SET Descrizione=CONVERT(" + (Hex ($sample + ' P')) + " USING utf8mb4) WHERE id=$payment AND AziendeID=$company;") -Write
            Open-Step2 $b
            $names = Get-RadioNames $b '[id*=gvVettori] input[type=radio]'
            $payNames = Get-RadioNames $b '[id*=gvPagamento] input[type=radio]'
            Check ((Name-Of $names $carrier) -ceq ($sample + ' V')) ('L03 nome del vettore uguale al testo: ' + (Name-Of $names $carrier))
            Check ((Name-Of $payNames $payment) -ceq ($sample + ' P')) ('L04 nome del pagamento uguale al testo: ' + (Name-Of $payNames $payment))
            Start-Sleep -Milliseconds 1500
            Invoke-KsClick $b '#MainContent_btnVaiConfermaOrdine'; Start-Sleep -Milliseconds 3000; Wait-Load $b
            $ship = [string](Invoke-KsJs $b '(document.getElementById("MainContent_lblConfirmShippingMethod")||{}).textContent||""')
            $pay = [string](Invoke-KsJs $b '(document.getElementById("MainContent_lblConfirmPaymentMethod")||{}).textContent||""')
            Check ($ship -ceq ($sample + ' V')) ('L06 riepilogo della conferma, vettore: ' + $ship)
            Check ($pay -ceq ($sample + ' P')) ('L07 riepilogo della conferma, pagamento: ' + $pay)
        }
    } finally {
        foreach ($q in $restore) { $null = Invoke-Sql $q -Write }
        if ($restore.Count -gt 0) {
            $nowCarrier = Get-Scalar "SELECT HEX(Descrizione) AS ksval FROM vettori WHERE id=$carrier AND AziendeId=$company;"
            $nowPayment = Get-Scalar "SELECT HEX(Descrizione) AS ksval FROM pagamentitipo WHERE id=$payment AND AziendeID=$company;"
            Check ($nowCarrier -ceq $oldCarrier -and $nowPayment -ceq $oldPayment) 'L08 descrizioni del LAB rimesse identiche (HEX)'
        }
        Stop-KsBrowser $b
        Close-LabSite
    }
}

if ($failures.Count -eq 0) { Write-Output ('CART_METHOD_NAMES_PASS checks=' + $passes); exit 0 }
Write-Output ('CART_METHOD_NAMES_FAIL passes=' + $passes + ' failures=' + $failures.Count)
$failures | ForEach-Object { Write-Output (' - ' + $_) }
exit 1
