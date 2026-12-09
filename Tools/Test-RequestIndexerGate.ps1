[CmdletBinding()]
param([switch]$SkipMutants)

# REQUEST-INDEXER-GATE-1A. Nel sito un parametro si legge dalla sua collezione (QueryString, Form, Cookies), mai con le letture "miste" di
# HttpRequest che cercano anche nei cookie (anche del dominio padre) e nelle variabili del server: Request(key), Request.Item(key),
# Request!key, Request.Params(key), Request.Unvalidated(key), Request.Unvalidated.Item(key) e With Request ... .Item(key). Nato da
# SEARCH-SUGGEST-REQUEST-INDEXER-1A. Stesse regole per i parametri chiamati req (req As HttpRequest nel sito) e per i nomi tra [ ].
# File controllati: quelli versionati (git ls-files) con estensione .vb .aspx .ascx .master .ashx .asmx .asax, fuori da Tools/.
# Commenti: si tolgono SOLO le righe di commento intere dei .vb (apostrofo, anche tipografico, o REM) e mai nei .vb con "<%=" (XML literal);
# nel markup e negli handler non si toglie nulla. Un commento in coda o una stringa che citano Request( sono falsi positivi a fail chiuso.
# Controllo testuale, non per tipi: un alias con un altro nome (Dim r = Request : r("q")), CallByName e riflessione non sono visti.
# Casi in memoria (M01-M30) che passano dallo stesso filtro dei file dell'albero vero; albero vero (MT0), albero con un file violatore (MT1),
# harness di Tools/ (MT2). Almeno un file per estensione presente, anche con -SkipMutants. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$requiredExtensions = @('.vb', '.aspx', '.ascx', '.master', '.ashx', '.asax')

# --- regole ---
# Separatore: spazi e a capo, o la continuazione di riga di VB (spazio, _, fine riga). Request_ resta un altro nome.
$sep = '(?:\s|(?<=\s)_(?=[ \t]*\r?\n))*'
function Get-NameRe([string]$Names) { return ('(?:\[(?:' + $Names + ')\]|\b(?:' + $Names + ')\b)') }
$req = Get-NameRe 'Request|req'
$member = Get-NameRe 'Params|Item'
$unv = Get-NameRe 'Unvalidated'
$rules = @(
    @{ Id = 'R1_INDICIZZATORE'; Re = ('(?i)' + $req + $sep + '\(') },
    @{ Id = 'R2_PARAMS_ITEM'; Re = ('(?i)' + $req + $sep + '\.' + $sep + $member) },
    @{ Id = 'R3_BANG'; Re = ('(?i)' + $req + $sep + '!') },
    @{ Id = 'R4_UNVALIDATED'; Re = ('(?i)' + $unv + $sep + '(?:\(|!|\.' + $sep + $member + ')') },
    @{ Id = 'R5_WITH'; Re = ('(?im)^[ \t]*With[ \t]+[^\r\n]*?(?:' + $req + '|' + $unv + ')[ \t]*\r?$') }
)

function Test-IsScanned([string]$Path) {
    if ($Path -match '^(?i)Tools/') { return $false }
    return ($Path -match '(?i)\.(vb|aspx|ascx|master|ashx|asmx|asax)$')
}

function Remove-CommentLines([string]$Path, [string]$Text) {
    if ($Path -notmatch '(?i)\.vb$' -or $Text.Contains('<%=')) { return $Text }
    $lines = $Text -split "`n"
    for ($n = 0; $n -lt $lines.Count; $n++) {
        $t = $lines[$n].TrimStart()
        if ($t.Length -eq 0) { continue }
        $first = [int][char]$t[0]
        if ($first -eq 0x27 -or $first -eq 0x2018 -or $first -eq 0x2019 -or $t -match '^(?i)REM(\s|$)') { $lines[$n] = '' }
    }
    return ($lines -join "`n")
}
# --- fine regole ---

function Find-Violations([string]$Path, [string]$Text) {
    $found = New-Object 'System.Collections.Generic.List[string]'
    $clean = Remove-CommentLines $Path $Text
    foreach ($rule in $rules) {
        foreach ($m in [regex]::Matches($clean, $rule.Re)) {
            $line = 1 + ([regex]::Matches($clean.Substring(0, $m.Index), "`n")).Count
            $found.Add($Path + ':' + $line + ' ' + $rule.Id + ' ' + $m.Value.Trim())
        }
    }
    return , $found
}

function Find-TreeViolations($Files) {
    # Ogni testo, vero o di prova, passa dallo stesso filtro dei file.
    $all = New-Object 'System.Collections.Generic.List[string]'
    foreach ($f in $Files) {
        if (-not (Test-IsScanned $f.Path)) { continue }
        foreach ($v in (Find-Violations $f.Path $f.Text)) { $all.Add($v) }
    }
    return , $all
}

function Get-TreeFiles {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $raw = & git -C $root -c core.quotePath=false ls-files -z 2>$null
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    if ($code -ne 0) { throw 'REQUEST_INDEXER git ls-files fallito' }
    $all = @(([string]($raw -join "`n")).Split([char]0) | Where-Object { $_ -ne '' })
    $files = New-Object 'System.Collections.Generic.List[object]'
    foreach ($p in $all) {
        if (-not (Test-IsScanned $p)) { continue }
        $full = Join-Path $root ($p -replace '/', '\')
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw ('REQUEST_INDEXER file versionato assente: ' + $p) }
        $files.Add(@{ Path = $p; Text = [IO.File]::ReadAllText($full) })
    }
    return , $files
}

$files = Get-TreeFiles
$fails = New-Object 'System.Collections.Generic.List[string]'
foreach ($ext in $requiredExtensions) {
    $n = @($files | Where-Object { $_.Path.EndsWith($ext, [StringComparison]::OrdinalIgnoreCase) }).Count
    if ($n -lt 1) { $fails.Add('nessun file ' + $ext + ' controllato') }
}
foreach ($v in (Find-TreeViolations $files)) { $fails.Add($v) }
foreach ($f in $fails) { Write-Host ('  FAIL ' + $f) }
if ($fails.Count -eq 0) { Write-Host ('  ok   nessuna lettura mista di Request in ' + $files.Count + ' file del sito (' + ($requiredExtensions -join ' ') + ')') }

if (-not $SkipMutants) {
    $q = [char]0x22
    $a = [char]0x27
    $rq = 'Request(' + $q + 'q' + $q + ')'
    $nl = "`r`n"
    $cases = @(
        @{ Id = 'M01_INDICIZZATORE'; Path = 'p.aspx.vb'; Text = ('Dim v = ' + $rq); Hit = $true },
        @{ Id = 'M02_MINUSCOLO_ME'; Path = 'p.vb'; Text = ('dim v = me.request (' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M03_PARAMS'; Path = 'p.vb'; Text = ('Dim v = HttpContext.Current.Request.Params(' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M04_ITEM'; Path = 'p.vb'; Text = ('Dim v = context.Request.Item(' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M05_BANG'; Path = 'p.vb'; Text = 'Dim v = Request!q'; Hit = $true },
        @{ Id = 'M06_UNVALIDATED'; Path = 'p.vb'; Text = ('Dim v = Request.Unvalidated(' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M07_UNVALIDATED_ITEM'; Path = 'p.vb'; Text = ('Dim v = Request.Unvalidated.Item(' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M08_CONTINUAZIONE'; Path = 'p.vb'; Text = ('Dim v = Request _' + $nl + '    .Params(' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M09_APOSTROFO_IN_STRINGA'; Path = 'p.vb'; Text = ('Dim s = ' + $q + 'l' + $a + 'articolo' + $q + ' : Dim v = ' + $rq); Hit = $true },
        @{ Id = 'M10_MARKUP_APOSTROFO_HTML'; Path = 'p.aspx'; Text = ('<a title=' + $a + 'x' + $a + '><%= ' + $rq + ' %></a>'); Hit = $true },
        @{ Id = 'M11_ASHX'; Path = 'h.ashx'; Text = ('<%@ WebHandler Language=' + $q + 'VB' + $q + ' Class=' + $q + 'H' + $q + ' %>' + $nl + 'Dim v = context.Request.Params(' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M12_COMMENTO_IN_CODA_FAIL_CHIUSO'; Path = 'p.vb'; Text = ('Dim v = 1 ' + $a + ' prima era ' + $rq); Hit = $true },
        @{ Id = 'M13_RIGA_REM'; Path = 'p.vb'; Text = ('    REM Request.Params(' + $q + 'q' + $q + ')'); Hit = $false },
        @{ Id = 'M14_RIGA_COMMENTO'; Path = 'p.vb'; Text = ('Dim v = 1' + $nl + '        ' + $a + ' prima era ' + $rq); Hit = $false },
        @{ Id = 'M15_COLLEZIONI_ESPLICITE'; Path = 'p.vb'; Text = ('Dim v = Request.QueryString(' + $q + 'q' + $q + ') & Request.Unvalidated.Form(' + $q + 'f' + $q + ') & req.Cookies(' + $q + 'c' + $q + ').Value & New HttpRequest(' + $q + $q + ', ' + $q + 'http://x/' + $q + ', ' + $q + $q + ').Path & SendRequest(1) & Request_ (2) & Requested(3)' + $nl + 'With Request.QueryString' + $nl + 'End With'); Hit = $false },
        @{ Id = 'M16_RIGA_GIUSTA'; Path = 'p.aspx'; Text = ('<p>' + $nl + '</p>' + $nl + '<%= Request.Params(' + $q + 'q' + $q + ') %>'); Hit = $true; Line = 3 },
        @{ Id = 'M17_XML_LITERAL'; Path = 'p.vb'; Text = ('Dim x = <a v=' + $a + 'x' + $a + '><%= ' + $rq + ' %></a>'); Hit = $true },
        @{ Id = 'M18_XML_LITERAL_RIGA_APOSTROFO'; Path = 'p.vb'; Text = ('Dim x = <a>' + $nl + $a + 'testo <%= ' + $rq + ' %>' + $nl + '</a>'); Hit = $true },
        @{ Id = 'M19_ASHX_COMMENTO_SERVER_IN_STRINGA'; Path = 'h.ashx'; Text = ('Dim a = ' + $q + '<%--' + $q + ' : Dim v = context.' + $rq + ' : Dim b = ' + $q + '--%>' + $q); Hit = $true },
        @{ Id = 'M20_PARENTESI_QUADRE'; Path = 'p.vb'; Text = ('Dim v = [Request](' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M21_ITEM_QUADRE'; Path = 'p.vb'; Text = ('Dim v = Request.[Item](' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M22_PARAMS_QUADRE'; Path = 'p.vb'; Text = ('Dim v = Me.[Request].[Params](' + $q + 'q' + $q + ')'); Hit = $true },
        @{ Id = 'M23_WITH'; Path = 'p.vb'; Text = ('With HttpContext.Current.Request' + $nl + '    Dim v = .Item(' + $q + 'q' + $q + ')' + $nl + 'End With'); Hit = $true },
        @{ Id = 'M24_WITH_UNVALIDATED'; Path = 'p.vb'; Text = ('With Request.Unvalidated' + $nl + '    Dim v = !q' + $nl + 'End With'); Hit = $true },
        @{ Id = 'M25_REQ'; Path = 'App_Code/m.vb'; Text = ('Dim v = req(' + $q + 'q' + $q + ') & req.Params(' + $q + 'p' + $q + ')'); Hit = $true },
        @{ Id = 'M26_GLOBAL_ASAX_COMMENTO_VB'; Path = 'Global.asax'; Text = ('<script runat=' + $q + 'server' + $q + '>' + $nl + $a + ' ' + $rq + $nl + '</script>'); Hit = $true },
        @{ Id = 'M27_MAIUSCOLE_ESTENSIONE'; Path = 'X.ASPX'; Text = ('<%: ' + $rq + ' %>'); Hit = $true },
        @{ Id = 'M28_TOOLS_ESCLUSO'; Path = 'Tools/x.vb'; Text = ('Dim v = ' + $rq); Hit = $false },
        @{ Id = 'M29_JS_ESCLUSO'; Path = 'Public/x.js'; Text = ('var v = ' + $rq); Hit = $false },
        @{ Id = 'M30_RIGA_COMMENTO_TIPOGRAFICO'; Path = 'p.vb'; Text = ('    ' + [char]0x2019 + ' ' + $rq); Hit = $false }
    )
    foreach ($c in $cases) {
        $v = Find-TreeViolations @(@{ Path = $c.Path; Text = $c.Text })
        $ok = (($v.Count -gt 0) -eq $c.Hit)
        if ($ok -and $c.ContainsKey('Line')) { $ok = ($v.Count -eq 1 -and $v[0] -like ($c.Path + ':' + $c.Line + ' *')) }
        if ($ok) { Write-Host ('  ok   ' + $c.Id) } else { Write-Host ('  FAIL ' + $c.Id + ' (' + $v.Count + ' violazioni)'); $fails.Add($c.Id) }
    }
    $scanCases = @(
        @{ P = 'x.aspx'; S = $true }, @{ P = 'x.ascx'; S = $true }, @{ P = 'Page.master'; S = $true }, @{ P = 'x.ashx'; S = $true },
        @{ P = 'x.asmx'; S = $true }, @{ P = 'Global.asax'; S = $true }, @{ P = 'App_Code/x.vb'; S = $true }, @{ P = 'X.ASPX'; S = $true },
        @{ P = 'Tools/x.vb'; S = $false }, @{ P = 'tools/x.aspx'; S = $false }, @{ P = 'x.js'; S = $false }, @{ P = 'x.aspx.bak'; S = $false }
    )
    $badScan = @($scanCases | Where-Object { (Test-IsScanned $_.P) -ne $_.S } | ForEach-Object { $_.P })
    if ($badScan.Count -eq 0) { Write-Host ('  ok   MS filtro dei file: ' + $scanCases.Count + ' percorsi') } else { Write-Host ('  FAIL MS filtro dei file: ' + ($badScan -join ', ')); $fails.Add('MS') }
    $mt0 = Find-TreeViolations $files
    if ($mt0.Count -eq 0) { Write-Host '  ok   MT0 albero vero senza violazioni' } else { Write-Host '  FAIL MT0'; $fails.Add('MT0') }
    $bad = New-Object 'System.Collections.Generic.List[object]'
    foreach ($f in $files) { $bad.Add($f) }
    $bad.Add(@{ Path = 'App_Code/Finto.vb'; Text = ('Dim v = Request.Params(' + $q + 'q' + $q + ')') })
    if ((Find-TreeViolations $bad).Count -eq 1) { Write-Host '  ok   MT1 albero con un file violatore: una violazione' } else { Write-Host '  FAIL MT1'; $fails.Add('MT1') }
    $harness = 'Tools/SearchSuggestCommercialContextHarness.vb'
    $hv = Find-Violations $harness ([IO.File]::ReadAllText((Join-Path $root ($harness -replace '/', '\'))))
    if (-not (Test-IsScanned $harness) -and $hv.Count -ge 2) { Write-Host ('  ok   MT2 Tools/ escluso; senza esclusione l' + $a + 'harness darebbe ' + $hv.Count + ' violazioni') } else { Write-Host '  FAIL MT2'; $fails.Add('MT2') }
}

if ($fails.Count -ne 0) { Write-Host ('REQUEST_INDEXER FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'REQUEST_INDEXER PASS'
exit 0
