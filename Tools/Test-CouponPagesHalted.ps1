[CmdletBinding()]
param([string]$RepositoryRoot = '')

# SITE-COUPON-PAGES-HALT-1A. Le pagine coupon/groupon (STANDBY dal 23/10/2026) sono FERME per decisione del PO (15/12/2026, prerequisito del pool
# delle connessioni): ogni richiesta riceve 503 con testo fisso e non parte il ciclo della pagina, quindi ne il code-behind ne gli SqlDataSource dei
# .aspx e di Coupon.master aprono connessioni. Nel carrello i due lettori dei buoni sconto chiudono il reader (e con lui la connessione) in un Finally.
# Prova statica a elenco chiuso (stesso modello di Test-MarketplacePagesHalted.ps1):
#  1. per ogni pagina una sola dichiarazione attiva di ProcessRequest, firma esatta, corpo uguale riga per riga alle 10 istruzioni ammesse;
#  2. nessun Sub New, MyBase, #If; fuori dai metodi le sole righe "As New" di oggi;
#  3. il .aspx dichiara CodeFile e Inherits della classe;
#  4. carrello.aspx.vb: Try subito dopo "If dr IsNot Nothing Then" e Finally con il solo dr.Close() nei due lettori dei buoni sconto; un solo ExecuteReader
#     con CloseConnection e 3 chiamanti, tutti con Finally;
#  5. aggiungi.aspx.vb: Coupon e Groupon fermi (503) prima di ogni lettura o scrittura, GestisciCoupon non chiamata;
#  6. in tutto il sito Coupon_Codice_Controllo mai valorizzata e Coupon_idArticolo valorizzata solo da ordine_coupon (ferma).
# (B) Mutazioni che devono far fallire la prova. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = if ($RepositoryRoot) { (Resolve-Path -LiteralPath $RepositoryRoot).Path.TrimEnd('\') } else { Split-Path -Parent $PSScriptRoot }

$pages = @(
    @{ Class = 'carrello_groupon'; Fields = @() },
    @{ Class = 'coupon'; Fields = @() },
    @{ Class = 'coupon_dettagli'; Fields = @() },
    @{ Class = 'coupon_esito_acquisto'; Fields = @() },
    @{ Class = 'coupon_opzioni'; Fields = @() },
    @{ Class = 'coupon_stampa'; Fields = @() },
    @{ Class = 'coupon_utente'; Fields = @('Dim conn As New MySqlConnection', 'Dim cmd As New MySqlCommand') },
    @{ Class = 'lista_coupon'; Fields = @() },
    @{ Class = 'ok_groupon'; Fields = @() },
    @{ Class = 'ordine_coupon'; Fields = @() }
)
$signature = '^Public\s+Overrides\s+Sub\s+ProcessRequest\s*\(\s*ByVal\s+context\s+As\s+System\.Web\.HttpContext\s*\)$'
$allowedBody = @(
    'Dim r As System.Web.HttpResponse = context.Response',
    'r.Clear()',
    'r.StatusCode = 503',
    'r.StatusDescription = "Service Unavailable"',
    'r.TrySkipIisCustomErrors = True',
    'r.Cache.SetCacheability(System.Web.HttpCacheability.NoCache)',
    'r.Cache.SetNoStore()',
    'r.ContentType = "text/plain"',
    'r.Charset = "utf-8"',
    'r.Write("Pagina temporaneamente ferma")'
)

# Toglie il commento (apostrofo fuori dalle stringhe, oppure REM come istruzione, anche dopo ':'), normalizza gli spazi.
function Get-ActiveCode([string]$line) {
    $inString = $false; $cut = $line.Length
    for ($k = 0; $k -lt $line.Length; $k++) {
        $c = $line[$k]
        if ($c -eq '"') { $inString = -not $inString; continue }
        if ($inString) { continue }
        if ($c -eq "'") { $cut = $k; break }
        if (($k -eq 0 -or $line.Substring(0, $k).Trim() -eq '' -or $line.Substring(0, $k).TrimEnd().EndsWith(':')) -and $line.Substring($k) -match '^(?i)REM(\s|$)') { $cut = $k; break }
    }
    return (($line.Substring(0, $cut)) -replace '\s+', ' ').Trim()
}

function Test-HaltedPage($page, [string]$vbText, [string]$aspxText) {
    $errors = New-Object System.Collections.Generic.List[string]
    $name = $page.Class + '.aspx.vb'
    $active = @(($vbText.TrimStart([char]0xFEFF) -split "\r?\n") | ForEach-Object { Get-ActiveCode $_ })

    if (@($active | Where-Object { $_ -match '^#' }).Count -gt 0) { $errors.Add($name + ': direttive #If/#Const non ammesse') }
    if (@($active | Where-Object { $_ -match '(?i)\bSub\s+New\b' }).Count -gt 0) { $errors.Add($name + ': Sub New non ammesso') }
    if (@($active | Where-Object { $_ -match '(?i)\bMyBase\b' }).Count -gt 0) { $errors.Add($name + ': MyBase non ammesso') }
    if (@($active | Where-Object { $_ -match '(?i)\bProperty\b' }).Count -gt 0) { $errors.Add($name + ': Property non ammessa') }
    if (@($active | Where-Object { $_ -match '(?i)^Partial Class ' + [regex]::Escape($page.Class) + '$' }).Count -ne 1) { $errors.Add($name + ': classe ' + $page.Class + ' non trovata') }

    $decl = @(for ($i = 0; $i -lt $active.Length; $i++) { if ($active[$i] -match '(?i)\bProcessRequest\b' -and $active[$i] -match '(?i)\bSub\b' -and $active[$i] -notmatch '(?i)^End Sub') { $i } })
    if ($decl.Count -ne 1) { $errors.Add($name + ': attese 1 dichiarazione di ProcessRequest, trovate ' + $decl.Count) }
    else {
        $i0 = $decl[0]
        if ($active[$i0] -notmatch $signature) { $errors.Add($name + ': firma di ProcessRequest diversa: ' + $active[$i0]) }
        $body = New-Object System.Collections.Generic.List[string]
        $closed = $false
        for ($j = $i0 + 1; $j -lt $active.Length; $j++) {
            if ($active[$j] -eq '') { continue }
            if ($active[$j] -match '(?i)^End Sub$') { $closed = $true; break }
            $body.Add($active[$j])
        }
        if (-not $closed) { $errors.Add($name + ': ProcessRequest senza End Sub') }
        elseif (($body -join "`n") -cne ($allowedBody -join "`n")) { $errors.Add($name + ': il corpo di ProcessRequest non e l''elenco chiuso ammesso') }
    }
    if (@($active | Where-Object { $_ -match '(?i)\bProcessRequest\b' }).Count -ne 1) { $errors.Add($name + ': ProcessRequest nominato altrove') }

    $depth = 0
    foreach ($l in $active) {
        if ($l -match '(?i)^(Public |Protected |Private |Friend )?(Shared )?(Overrides |Overridable |Overloads )*(Sub|Function|Property) ') { $depth++; continue }
        if ($l -match '(?i)^End (Sub|Function|Property)$') { $depth--; continue }
        if ($depth -eq 0 -and $page.Fields -cnotcontains $l -and $l -notmatch '(?i)^(Partial Class |End Class$|Inherits |Imports |Const )' -and ($l -match '(?i)\bAs\s+New\b' -or ($l -match '=' -and $l -notmatch '=\s*(-?\d+(\.\d+)?|"[^"]*"|True|False|Nothing)$'))) { $errors.Add($name + ': campo con inizializzatore non ammesso: ' + $l) }
    }

    $head = $aspxText.TrimStart([char]0xFEFF)
    $m = [regex]::Match($head, '<%@\s*(Page|Master)\b[^%]*%>')
    if (-not $m.Success -or $m.Value -notmatch ('\bCodeFile="' + [regex]::Escape($page.Class) + '\.aspx\.vb"') -or $m.Value -notmatch ('\bInherits="' + [regex]::Escape($page.Class) + '"')) { $errors.Add($page.Class + '.aspx: la direttiva non punta a CodeFile e Inherits della classe') }
    if ($aspxText -match '(?i)<script[^>]*runat\s*=\s*"?server') { $errors.Add($page.Class + '.aspx: blocco script runat=server non ammesso') }
    return $errors
}

# Carrello: in ciascuna funzione, subito dopo "If dr IsNot Nothing Then" c'e "Try"; il Finally contiene SOLO "dr.Close()" seguito da "End Try";
# nessun altro uso di dr fra la dichiarazione e il Try (a parte l'assegnazione del reader), nessun altro dr.Close(), nessun Catch.
function Test-VoucherReaders([string]$text) {
    $errors = New-Object System.Collections.Generic.List[string]
    $active = @(($text.TrimStart([char]0xFEFF) -split "\r?\n") | ForEach-Object { Get-ActiveCode $_ } | Where-Object { $_ -ne '' })
    foreach ($fn in 'getUtilizzoBuonoSconto', 'getBuonoScontoCodice') {
        $start = -1
        for ($i = 0; $i -lt $active.Length; $i++) { if ($active[$i] -match ('(?i)^(Public |Protected |Private )?Function ' + $fn + '\(')) { $start = $i; break } }
        if ($start -lt 0) { $errors.Add('carrello.aspx.vb: ' + $fn + ' non trovata'); continue }
        $stop = -1
        for ($j = $start + 1; $j -lt $active.Length; $j++) { if ($active[$j] -match '(?i)^End Function$') { $stop = $j; break } }
        if ($stop -lt 0) { $errors.Add('carrello.aspx.vb: ' + $fn + ' senza End Function'); continue }
        $body = @($active[($start + 1)..($stop - 1)])
        $ifAt = -1
        for ($k = 0; $k -lt $body.Length; $k++) { if ($body[$k] -match '(?i)^If dr IsNot Nothing Then$') { $ifAt = $k; break } }
        if ($ifAt -lt 0 -or ($ifAt + 1) -ge $body.Length -or $body[$ifAt + 1] -notmatch '(?i)^Try$') { $errors.Add('carrello.aspx.vb: ' + $fn + ': manca "Try" subito dopo "If dr IsNot Nothing Then"'); continue }
        for ($k = 0; $k -lt $ifAt; $k++) {
            if ($body[$k] -match '(?i)\bdr\b' -and $body[$k] -notmatch '(?i)^Dim dr As MySqlDataReader = ExecuteQueryGetDataReader\(') { $errors.Add('carrello.aspx.vb: ' + $fn + ': uso di dr prima del Try: ' + $body[$k]) }
        }
        $fin = @(for ($k = 0; $k -lt $body.Length; $k++) { if ($body[$k] -match '(?i)^Finally$') { $k } })
        if ($fin.Count -ne 1 -or ($fin[0] + 2) -ge $body.Length -or $body[$fin[0] + 1] -notmatch '(?i)^dr\.Close\(\)$' -or $body[$fin[0] + 2] -notmatch '(?i)^End Try$') { $errors.Add('carrello.aspx.vb: ' + $fn + ': il Finally deve contenere solo dr.Close() e chiudersi con End Try'); continue }
        if (@($body | Where-Object { $_ -match '(?i)\bdr\s*\.\s*(Close|Dispose)\b' }).Count -ne 1) { $errors.Add('carrello.aspx.vb: ' + $fn + ': atteso un solo dr.Close()') }
        if (@($body | Where-Object { $_ -match '(?i)^(Catch\b|Try$)' }).Count -ne 1) { $errors.Add('carrello.aspx.vb: ' + $fn + ': un solo Try e nessun Catch') }
    }
    return $errors
}

# Carrello: un solo ExecuteReader con CloseConnection (dentro ExecuteQueryGetDataReader) e esattamente 3 chiamanti, ciascuno con dr.Close() in un Finally.
function Test-ReaderCallers([string]$text) {
    $errors = New-Object System.Collections.Generic.List[string]
    $active = @(($text.TrimStart([char]0xFEFF) -split "\r?\n") | ForEach-Object { Get-ActiveCode $_ } | Where-Object { $_ -ne '' })
    $returns = @($active | Where-Object { $_ -match '(?i)CommandBehavior\.CloseConnection' })
    if ($returns.Count -ne 1 -or $returns[0] -cne 'Return cmd.ExecuteReader(CommandBehavior.CloseConnection)') { $errors.Add('carrello.aspx.vb: atteso un solo "Return cmd.ExecuteReader(CommandBehavior.CloseConnection)"') }
    $calls = @(for ($i = 0; $i -lt $active.Length; $i++) { if ($active[$i] -match '(?i)\bExecuteQueryGetDataReader\s*\(' -and $active[$i] -notmatch '(?i)\bFunction\s+ExecuteQueryGetDataReader\b') { $i } })
    if ($calls.Count -ne 3) { $errors.Add('carrello.aspx.vb: attesi 3 chiamanti di ExecuteQueryGetDataReader, trovati ' + $calls.Count) }
    foreach ($c in $calls) {
        $ok = $false
        for ($j = $c + 1; $j -lt [Math]::Min($active.Length, $c + 40); $j++) {
            if ($active[$j] -match '(?i)^End (Sub|Function)$') { break }
            if ($active[$j] -match '(?i)^Finally$' -and ($j + 1) -lt $active.Length -and $active[$j + 1] -match '(?i)^dr\.Close\(\)$') { $ok = $true; break }
        }
        if (-not $ok) { $errors.Add('carrello.aspx.vb: il chiamante alla riga attiva ' + $c + ' non chiude dr in un Finally') }
    }
    return $errors
}

# aggiungi.aspx.vb: nessuna chiamata attiva a GestisciCoupon; il blocco 503 per Coupon/Groupon sta prima del ramo Groupon e prima di ogni uso di Session.
$addBlock = @(
    'If String.Equals(idParam, "Coupon", StringComparison.OrdinalIgnoreCase) OrElse isGrouponFlow Then',
    'Response.StatusCode = 503',
    'Response.StatusDescription = "Service Unavailable"',
    'Response.TrySkipIisCustomErrors = True',
    'Response.Cache.SetCacheability(System.Web.HttpCacheability.NoCache)',
    'Response.Cache.SetNoStore()',
    'Response.ContentType = "text/plain"',
    'Response.Write("Pagina temporaneamente ferma")',
    'Context.ApplicationInstance.CompleteRequest()',
    'Return',
    'End If'
)
function Test-AddEntry([string]$text) {
    $errors = New-Object System.Collections.Generic.List[string]
    $active = @(($text.TrimStart([char]0xFEFF) -split "\r?\n") | ForEach-Object { Get-ActiveCode $_ } | Where-Object { $_ -ne '' })
    if (@($active | Where-Object { $_ -match '(?i)\bGestisciCoupon\b' -and $_ -notmatch '(?i)\bSub\s+GestisciCoupon\b' }).Count -gt 0) { $errors.Add('aggiungi.aspx.vb: GestisciCoupon chiamata') }
    $load = -1
    for ($i = 0; $i -lt $active.Length; $i++) { if ($active[$i] -match '(?i)^Protected Sub Page_Load\(') { $load = $i; break } }
    $at = -1
    for ($i = [Math]::Max($load, 0); $i -lt $active.Length; $i++) { if ($active[$i] -ceq $addBlock[0]) { $at = $i; break } }
    if ($load -lt 0 -or $at -lt 0) { $errors.Add('aggiungi.aspx.vb: blocco di arresto Coupon/Groupon non trovato in Page_Load'); return $errors }
    if ((($active[$at..($at + $addBlock.Length - 1)]) -join "`n") -cne ($addBlock -join "`n")) { $errors.Add('aggiungi.aspx.vb: il blocco di arresto non e l''elenco chiuso ammesso') }
    $grp = -1
    for ($i = $load; $i -lt $active.Length; $i++) { if ($active[$i] -match '(?i)^If isGrouponFlow Then$') { $grp = $i; break } }
    if ($grp -ge 0 -and $grp -lt $at) { $errors.Add('aggiungi.aspx.vb: il ramo Groupon viene prima del blocco di arresto') }
    for ($i = $load + 1; $i -lt $at; $i++) { if ($active[$i] -match '(?i)\bSession\s*\(|\bExecute|\bMySql|ClearTemporaryCartSession') { $errors.Add('aggiungi.aspx.vb: lettura o scrittura prima del blocco di arresto: ' + $active[$i]) } }
    return $errors
}

# Chiavi di sessione coupon: Coupon_Codice_Controllo mai valorizzata (solo ""), Coupon_idArticolo solo = 0 o in ordine_coupon (pagina ferma).
function Test-CouponSessionKeys([hashtable]$files) {
    $errors = New-Object System.Collections.Generic.List[string]
    foreach ($k in $files.Keys) {
        $active = @(($files[$k].TrimStart([char]0xFEFF) -split "\r?\n") | Where-Object { $_ -match 'Coupon_(Codice_Controllo|idArticolo)' } | ForEach-Object { Get-ActiveCode $_ })
        foreach ($l in $active) {
            if ($l -match '(?i)Session\s*\(\s*"Coupon_Codice_Controllo"\s*\)\s*=(?!=)' -and $l -notmatch '(?i)Session\s*\(\s*"Coupon_Codice_Controllo"\s*\)\s*=\s*""\s*$') { $errors.Add($k + ': Coupon_Codice_Controllo valorizzata: ' + $l) }
            if ($l -match '(?i)^Session\s*\(\s*"Coupon_idArticolo"\s*\)\s*=' -and $l -notmatch '(?i)=\s*0$' -and $k -ne 'ordine_coupon.aspx.vb') { $errors.Add($k + ': Coupon_idArticolo valorizzata fuori da ordine_coupon: ' + $l) }
        }
    }
    return $errors
}

$failed = 0
$texts = @{}
foreach ($p in $pages) {
    $vb = [IO.File]::ReadAllText((Join-Path $root ($p.Class + '.aspx.vb')))
    $aspx = [IO.File]::ReadAllText((Join-Path $root ($p.Class + '.aspx')))
    $texts[$p.Class] = @{ Vb = $vb; Aspx = $aspx; Page = $p }
    $errs = @(Test-HaltedPage $p $vb $aspx)
    if ($errs.Count -gt 0) { $failed++; $errs | ForEach-Object { Write-Output ('FAIL ' + $_) } } else { Write-Output ('PASS ' + $p.Class) }
}
$cart = [IO.File]::ReadAllText((Join-Path $root 'carrello.aspx.vb'))
$cartErrs = @(Test-VoucherReaders $cart)
if ($cartErrs.Count -gt 0) { $failed++; $cartErrs | ForEach-Object { Write-Output ('FAIL ' + $_) } } else { Write-Output 'PASS carrello buoni sconto' }
$readerErrs = @(Test-ReaderCallers $cart)
if ($readerErrs.Count -gt 0) { $failed++; $readerErrs | ForEach-Object { Write-Output ('FAIL ' + $_) } } else { Write-Output 'PASS carrello chiamanti del lettore' }
$add = [IO.File]::ReadAllText((Join-Path $root 'aggiungi.aspx.vb'))
$addErrs = @(Test-AddEntry $add)
if ($addErrs.Count -gt 0) { $failed++; $addErrs | ForEach-Object { Write-Output ('FAIL ' + $_) } } else { Write-Output 'PASS aggiungi Coupon/Groupon fermi' }
$siteFiles = @{}
@('*.vb', '*.aspx', '*.ascx', '*.master', '*.ashx', '*.asax') | ForEach-Object { Get-ChildItem -LiteralPath $root -Recurse -File -Filter $_ } | Where-Object { $_.FullName.Substring($root.Length + 1) -notmatch '^(Tools|\.git|\.claude|\.ai-review|obj|bin|Bin|node_modules)\\' } | ForEach-Object { $t = [IO.File]::ReadAllText($_.FullName); if ($t -match 'Coupon_(Codice_Controllo|idArticolo)') { $siteFiles[$_.FullName.Substring($root.Length + 1)] = $t } }
$keyErrs = @(Test-CouponSessionKeys $siteFiles)
if ($keyErrs.Count -gt 0) { $failed++; $keyErrs | ForEach-Object { Write-Output ('FAIL ' + $_) } } else { Write-Output ('PASS chiavi di sessione coupon (' + $siteFiles.Count + ' file che le nominano)') }

# (B) Mutazioni: ciascuna deve essere intercettata.
function First-Replace([string]$text, [string]$pattern, [string]$replacement) { return ([regex]::new($pattern)).Replace($text, $replacement, 1) }
$writeLine = 'r\.Write\("Pagina temporaneamente ferma"\)'
$pageMutants = @(
    @{ N = 'override tolto (coupon_dettagli)'; C = 'coupon_dettagli'; T = (First-Replace $texts['coupon_dettagli'].Vb 'Public Overrides Sub ProcessRequest' 'Public Sub ProcessRequestOld') },
    @{ N = 'MyBase.ProcessRequest (ordine_coupon)'; C = 'ordine_coupon'; T = (First-Replace $texts['ordine_coupon'].Vb $writeLine ('r.Write("Pagina temporaneamente ferma")' + "`r`n        MyBase.ProcessRequest(context)")) },
    @{ N = 'stato 200 (coupon)'; C = 'coupon'; T = (First-Replace $texts['coupon'].Vb 'r\.StatusCode = 503' 'r.StatusCode = 200') },
    @{ N = 'Sub New (ok_groupon)'; C = 'ok_groupon'; T = (First-Replace $texts['ok_groupon'].Vb '(Inherits System\.Web\.UI\.Page)' ('$1' + "`r`n    Public Sub New()`r`n    End Sub")) },
    @{ N = 'campo nuovo (coupon_utente)'; C = 'coupon_utente'; T = (First-Replace $texts['coupon_utente'].Vb '(Dim cmd As New MySqlCommand)' ('$1' + "`r`n    Dim conn2 As New MySqlConnection(""x"")")) },
    @{ N = 'inizializzatore con chiamata (coupon_dettagli)'; C = 'coupon_dettagli'; T = (First-Replace $texts['coupon_dettagli'].Vb '(Public cont As Integer = 0)' ('$1' + "`r`n    Public conteggio2 As Integer = ApriConnessione()")) },
    @{ N = 'script runat=server nel .aspx (coupon)'; C = 'coupon'; A = ($texts['coupon'].Aspx + "`r`n<script runat=""server"">Dim x As Integer = 1</script>"); T = $texts['coupon'].Vb },
    @{ N = 'Inherits cambiato (lista_coupon)'; C = 'lista_coupon'; A = ($texts['lista_coupon'].Aspx -replace 'Inherits="lista_coupon"', 'Inherits="KeepStoreRetiredPage"'); T = $texts['lista_coupon'].Vb }
)
foreach ($m in $pageMutants) {
    $t = $texts[$m.C]
    $aspx = if ($m.ContainsKey('A')) { $m.A } else { $t.Aspx }
    if ($m.T -ceq $t.Vb -and $aspx -ceq $t.Aspx) { $failed++; Write-Output ('FAIL mutazione non applicabile: ' + $m.N); continue }
    if (@(Test-HaltedPage $t.Page $m.T $aspx).Count -gt 0) { Write-Output ('KILLED ' + $m.N) } else { $failed++; Write-Output ('FAIL mutazione sopravvissuta: ' + $m.N) }
}
$cartMutants = @(
    @{ N = 'Try tardivo dopo il Read (getUtilizzoBuonoSconto)'; T = (First-Replace $cart '(?s)(Function getUtilizzoBuonoSconto.*?If dr IsNot Nothing Then)(\r?\n\s*)Try(\r?\n)(\s*If dr\.HasRows Then\r?\n\s*dr\.Read\(\)\r?\n)' ('$1$2' + 'dr.Read()' + '$2' + 'Try$3$4')) },
    @{ N = 'Close condizionato (getBuonoScontoCodice)'; T = (First-Replace $cart '(?s)(Function getBuonoScontoCodice.*?Finally\r?\n)(\s*)dr\.Close\(\)' ('$1$2' + 'If False Then dr.Close()')) },

    @{ N = 'Finally tolto (getUtilizzoBuonoSconto)'; T = (First-Replace $cart '(?s)(Function getUtilizzoBuonoSconto.*?)\r?\n\s*Finally\r?\n' ('$1' + "`r`n")) },
    @{ N = 'dr.Close fuori dal Finally (getBuonoScontoCodice)'; T = (First-Replace $cart '(?s)(Function getBuonoScontoCodice.*?)Finally(\r?\n\s*)dr\.Close\(\)' ('$1' + 'Finally$2' + "'x`r`n        End Try`r`n        dr.Close()`r`n        Try")) },
    @{ N = 'doppio dr.Close (getBuonoScontoCodice)'; T = (First-Replace $cart '(?s)(Function getBuonoScontoCodice.*?)(dr\.Read\(\))' ('$1$2' + "`r`n                dr.Close()")) }
)
foreach ($m in $cartMutants) {
    if ($m.T -ceq $cart) { $failed++; Write-Output ('FAIL mutazione non applicabile: ' + $m.N); continue }
    if (@(Test-VoucherReaders $m.T).Count -gt 0) { Write-Output ('KILLED ' + $m.N) } else { $failed++; Write-Output ('FAIL mutazione sopravvissuta: ' + $m.N) }
}

$otherMutants = @(
    @{ N = 'CloseConnection tolto'; F = 'R'; T = ($cart -replace 'Return cmd\.ExecuteReader\(CommandBehavior\.CloseConnection\)', 'Return cmd.ExecuteReader()') },
    @{ N = 'quarto chiamante senza Finally'; F = 'R'; T = (First-Replace $cart '(Function getBuonoScontoCodice\(ByVal idBuonoSconto As Integer\) As String)' ('$1' + "`r`n    Dim dr2 As MySqlDataReader = ExecuteQueryGetDataReader(""id"", ""buoni_sconti"")")) },
    @{ N = 'GestisciCoupon richiamata'; F = 'A'; T = (First-Replace $add '(If String\.Equals\(idParam, "Coupon", StringComparison\.OrdinalIgnoreCase\) OrElse isGrouponFlow Then)' ('$1' + "`r`n            GestisciCoupon()")) },
    @{ N = 'stato 200 in aggiungi'; F = 'A'; T = (First-Replace $add 'Response\.StatusCode = 503' 'Response.StatusCode = 200') },
    @{ N = 'Session letta prima del blocco'; F = 'A'; T = (First-Replace $add '(\r?\n\s*'' 1\) COUPON E GROUPON FERMI)' ("`r`n        Session(""x"") = 1" + '$1')) },
    @{ N = 'Coupon_Codice_Controllo valorizzata'; F = 'K'; T = "Session(""Coupon_Codice_Controllo"") = cod" },
    @{ N = 'Coupon_idArticolo valorizzata nel carrello'; F = 'K'; T = "Session(""Coupon_idArticolo"") = idArt" },
    @{ N = 'campo con funzione senza parentesi'; F = 'P'; T = (First-Replace $texts['coupon_dettagli'].Vb '(Public cont As Integer = 0)' ('$1' + "`r`n    Public y As Integer = ApriConnessione")) },
    @{ N = 'campo con New senza As New'; F = 'P'; T = (First-Replace $texts['coupon_dettagli'].Vb '(Public cont As Integer = 0)' ('$1' + "`r`n    Private c As MySqlConnection = New MySqlConnection")) },
    @{ N = 'Property con inizializzatore'; F = 'P'; T = (First-Replace $texts['coupon_dettagli'].Vb '(Public cont As Integer = 0)' ('$1' + "`r`n    Public Property Q As Integer = ApriConnessione()")) }
)
foreach ($m in $otherMutants) {
    $base = switch ($m.F) { 'R' { $cart } 'A' { $add } 'P' { $texts['coupon_dettagli'].Vb } default { '' } }
    if ($m.F -ne 'K' -and $m.T -ceq $base) { $failed++; Write-Output ('FAIL mutazione non applicabile: ' + $m.N); continue }
    $errs = switch ($m.F) { 'R' { @(Test-ReaderCallers $m.T) } 'A' { @(Test-AddEntry $m.T) } 'K' { @(Test-CouponSessionKeys @{ 'carrello.aspx.vb' = $m.T }) } 'P' { @(Test-HaltedPage $texts['coupon_dettagli'].Page $m.T $texts['coupon_dettagli'].Aspx) } }
    if (@($errs).Count -gt 0) { Write-Output ('KILLED ' + $m.N) } else { $failed++; Write-Output ('FAIL mutazione sopravvissuta: ' + $m.N) }
}

if ($failed -gt 0) { Write-Output 'COUPON_PAGES_HALTED_FAIL'; exit 1 }
Write-Output 'COUPON_PAGES_HALTED_PASS'
exit 0
