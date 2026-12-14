[CmdletBinding()]
param([string]$RepositoryRoot = '')

# SITE-MARKETPLACE-PAGES-HALT-1A. ebay.aspx e amazon.aspx sono FERME (richiesta del PO 14/12/2026): ogni richiesta riceve 503 con testo fisso e non parte
# il ciclo della pagina, quindi il code-behind non apre connessioni (ebay.aspx.vb getAllData non chiudeva mai la connessione: con Pooling=true esaurirebbe il pool).
# Prova statica a elenco chiuso (stesso modello di Test-ExportAmazonClosed.ps1):
#  1. una sola dichiarazione attiva di ProcessRequest, con la firma esatta, e il suo corpo uguale riga per riga alle 11 istruzioni ammesse;
#  2. nessun Sub New, nessun altro gestore di eventi della pagina, nessun #If; fuori dai metodi l'unico "As New" e il client SOAP di oggi;
#  3. in Page_Load nessuna riga attiva nomina importOrders, exportFeeds, storeToken, getAllData, getDbConnection, Response.End o Response.Write;
#  4. il file .aspx e la sola direttiva Page con CodeFile e Inherits della classe.
# (B) Mutazioni che devono far fallire la prova. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = if ($RepositoryRoot) { (Resolve-Path -LiteralPath $RepositoryRoot).Path.TrimEnd('\') } else { Split-Path -Parent $PSScriptRoot }

$pages = @(
    @{ Vb = 'ebay.aspx.vb'; Aspx = 'ebay.aspx'; Class = 'ebay'; Soap = 'Dim ebayUtilities As New EbayUtilities.KsEbayServiceSoapClient' },
    @{ Vb = 'amazon.aspx.vb'; Aspx = 'amazon.aspx'; Class = 'amazon'; Soap = 'Dim amazonUtilities As New AmazonUtilities.ServiceSoapClient' }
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
$forbiddenInLoad = '(?i)\b(importOrders|exportFeeds|storeToken|getAllData|getDbConnection|Response\s*\.\s*(End|Write))\b'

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

function Test-HaltedSource($page, [string]$vbText, [string]$aspxText) {
    $errors = New-Object System.Collections.Generic.List[string]
    $name = $page.Vb
    $active = @(($vbText -split "\r?\n") | ForEach-Object { Get-ActiveCode $_ })

    if (@($active | Where-Object { $_ -match '^#' }).Count -gt 0) { $errors.Add($name + ': direttive #If/#Const non ammesse') }
    if (@($active | Where-Object { $_ -match '(?i)\bSub\s+New\b' }).Count -gt 0) { $errors.Add($name + ': Sub New non ammesso') }
    if (@($active | Where-Object { $_ -match '(?i)\bPage_(PreInit|Init|PreLoad|PreRender|Unload|InitComplete|LoadComplete|SaveStateComplete)\b' }).Count -gt 0) { $errors.Add($name + ': gestori di eventi della pagina non ammessi') }
    if (@($active | Where-Object { $_ -match '(?i)\bHandles\s+(Me|MyBase)\.' -and $_ -notmatch '(?i)^Protected Sub Page_Load\(ByVal sender As Object, ByVal e As System\.EventArgs\) Handles Me\.Load$' }).Count -gt 0) { $errors.Add($name + ': altri gestori Handles Me/MyBase non ammessi') }
    if (@($active | Where-Object { $_ -match '(?i)\bMyBase\b' }).Count -gt 0) { $errors.Add($name + ': MyBase non ammesso') }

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

    # Fuori dai metodi: l'unico "As New" ammesso e il client SOAP di oggi.
    $depth = 0
    foreach ($l in $active) {
        if ($l -match '(?i)^(Public |Protected |Private |Friend )?(Shared )?(Overrides )?(Sub|Function) ') { $depth++ ; continue }
        if ($l -match '(?i)^End (Sub|Function)$') { $depth--; continue }
        if ($depth -eq 0 -and $l -match '(?i)\bAs\s+New\b' -and $l -cne $page.Soap) { $errors.Add($name + ': campo con As New non ammesso: ' + $l) }
    }

    $loadStart = -1
    for ($i = 0; $i -lt $active.Length; $i++) { if ($active[$i] -match '(?i)^Protected Sub Page_Load\(') { $loadStart = $i; break } }
    if ($loadStart -lt 0) { $errors.Add($name + ': Page_Load non trovato') }
    else {
        for ($j = $loadStart + 1; $j -lt $active.Length; $j++) {
            if ($active[$j] -match '(?i)^End Sub$') { break }
            if ($active[$j] -match $forbiddenInLoad) { $errors.Add($name + ': Page_Load contiene ancora: ' + $active[$j]) }
        }
    }

    $directive = '<%@ Page Language="VB" AutoEventWireup="false" CodeFile="' + $page.Vb + '" Inherits="' + $page.Class + '" %>'
    if ($aspxText.TrimStart([char]0xFEFF).Trim() -cne $directive) { $errors.Add($page.Aspx + ': non e la sola direttiva attesa') }
    return $errors
}

$failed = 0
$texts = @{}
foreach ($p in $pages) {
    $vb = [IO.File]::ReadAllText((Join-Path $root $p.Vb))
    $aspx = [IO.File]::ReadAllText((Join-Path $root $p.Aspx))
    $texts[$p.Vb] = @{ Vb = $vb; Aspx = $aspx; Page = $p }
    $errs = @(Test-HaltedSource $p $vb $aspx)
    if ($errs.Count -gt 0) { $failed++; $errs | ForEach-Object { Write-Output ('FAIL ' + $_) } } else { Write-Output ('PASS ' + $p.Vb) }
}

# (B) Mutazioni: ciascuna deve essere intercettata.
function First-Replace([string]$text, [string]$pattern, [string]$replacement) { return ([regex]::new($pattern)).Replace($text, $replacement, 1) }
$e = $texts['ebay.aspx.vb'].Vb; $a = $texts['amazon.aspx.vb'].Vb
$writeLine = 'r\.Write\("Pagina temporaneamente ferma"\)'
$mutants = @(
    @{ N = 'stato 200 dopo il 503'; F = 'ebay.aspx.vb'; T = (First-Replace $e $writeLine ('r.Write("Pagina temporaneamente ferma")' + "`r`n        r.StatusCode = 200")) },
    @{ N = '503 dentro If False'; F = 'amazon.aspx.vb'; T = (First-Replace $a 'r\.StatusCode = 503' ("If False Then`r`n        r.StatusCode = 503`r`n        End If")) },
    @{ N = 'getDbConnection nell''override'; F = 'ebay.aspx.vb'; T = (First-Replace $e 'r\.Clear\(\)' ("r.Clear()`r`n        getDbConnection()")) },
    @{ N = 'MyBase.ProcessRequest'; F = 'amazon.aspx.vb'; T = (First-Replace $a $writeLine ('r.Write("Pagina temporaneamente ferma")' + "`r`n        MyBase.ProcessRequest(context)")) },
    @{ N = 'Response.End nell''override'; F = 'ebay.aspx.vb'; T = (First-Replace $e $writeLine ('r.Write("Pagina temporaneamente ferma")' + "`r`n        r.End()")) },
    @{ N = 'Call importOrders in Page_Load'; F = 'ebay.aspx.vb'; T = (First-Replace $e "'importOrders\(\)" 'Call importOrders') },
    @{ N = 'importOrders senza parentesi'; F = 'amazon.aspx.vb'; T = (First-Replace $a "'importOrders\(\)" 'importOrders') },
    @{ N = 'Me.exportFeeds in Page_Load'; F = 'ebay.aspx.vb'; T = (First-Replace $e "'exportFeeds\(\)" 'Me.exportFeeds()') },
    @{ N = 'commento tolto con REM'; F = 'amazon.aspx.vb'; T = (First-Replace $a "'Response\.End\(\)" 'Response.End()') },
    @{ N = 'Sub New che apre una connessione'; F = 'amazon.aspx.vb'; T = (First-Replace $a '(Partial Class amazon\r?\n\s*Inherits System\.Web\.UI\.Page)' ('$1' + "`r`n    Public Sub New()`r`n        Dim c = New MySqlConnection()`r`n    End Sub")) },
    @{ N = 'Protected Overrides'; F = 'ebay.aspx.vb'; T = (First-Replace $e 'Public Overrides Sub ProcessRequest' 'Protected Overrides Sub ProcessRequest') },
    @{ N = '#If False attorno all''override'; F = 'ebay.aspx.vb'; T = (First-Replace $e '(\s*Public Overrides Sub ProcessRequest)' ("`r`n#If False Then" + '$1')) },
    @{ N = 'secondo ProcessRequest'; F = 'amazon.aspx.vb'; T = (First-Replace $a '(\s*Protected Sub Page_Load)' ("`r`n    Public Overloads Sub ProcessRequest(ByVal n As Integer)`r`n    End Sub" + '$1')) },
    @{ N = 'Inherits cambiato nel .aspx'; F = 'ebay.aspx.vb'; A = ($texts['ebay.aspx.vb'].Aspx -replace 'Inherits="ebay"', 'Inherits="KeepStoreRetiredPage"'); T = $e }
)
foreach ($m in $mutants) {
    $t = $texts[$m.F]
    $aspx = if ($m.ContainsKey('A')) { $m.A } else { $t.Aspx }
    if ($m.T -ceq $t.Vb -and $aspx -ceq $t.Aspx) { $failed++; Write-Output ('FAIL mutazione non applicabile: ' + $m.N); continue }
    $errs = @(Test-HaltedSource $t.Page $m.T $aspx)
    if ($errs.Count -gt 0) { Write-Output ('KILLED ' + $m.N) } else { $failed++; Write-Output ('FAIL mutazione sopravvissuta: ' + $m.N) }
}

if ($failed -gt 0) { Write-Output 'MARKETPLACE_PAGES_HALTED_FAIL'; exit 1 }
Write-Output 'MARKETPLACE_PAGES_HALTED_PASS'
exit 0
