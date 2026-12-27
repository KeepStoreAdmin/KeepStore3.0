[CmdletBinding()]
param([switch]$SkipMutants)

# LEGACY-PAGES-CLEANUP-1A - pagine ritirate con il ponte 410 (decisione del PO 2026-11-29: pagine vecchie senza link).
# (A) prova unitaria del ponte (App_Code\KeepStoreRetiredPage.vb + Tools\KeepStoreRetiredPagesHarness.vb, HttpContext finto). (B) controlli sul sorgente: ogni pagina
# ritirata e una sola direttiva sul ponte, nessun code-behind, articolix_fix.vb tolto, ammissioni post-login tolte, esclusioni tenute, pagine con un chiamante NON ritirate
# (vetrina_interna: gestionale). I vecchi export dei feed sono ritirati da EXPORT-LEGACY-RETIRE-1A (prova HTTP: Test-ExportLegacyRetired.ps1). art_stampabile e vers_stampabile: ponte 301 a parte (Test-PrintPageRetired.ps1). (C) mutanti. Limite: nessuna prova HTTP reale su IIS (dichiarato).
# Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n").TrimStart([char]0xFEFF) }

$Retired = @('lastminute.aspx', 'wellcome.aspx', 'soundmp3.aspx', 'icecat.aspx', 'icecat_consult.aspx', 'diagnostic.aspx', 'xml_banner.aspx', 'click.aspx', 'articolix.aspx', 'export.aspx', 'export_csv.aspx')
$PageDirective = '<%@ Page Language="VB" AutoEventWireup="false" Inherits="KeepStoreRetiredPage" %>'
$HandlerDirective = '<%@ WebHandler Language="VB" Class="KeepStoreRetiredHandler" %>'
$Kept = @('vetrina_interna.aspx')

$src = @{ core = (Read-Repo 'App_Code\KeepStoreRetiredPage.vb'); login = (Read-Repo 'App_Code\PostLoginReturnUrlPolicy.vb'); ret = (Read-Repo 'App_Code\StorefrontReturnUrlPolicy.vb'); codebar = (Read-Repo 'codebar.ashx') }
foreach ($p in $Retired) { $src[$p] = Read-Repo $p }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsRetired-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

function Run-Unit([string]$core) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreRetiredPage.vb'; [IO.File]::WriteAllText($a, $core, $utf8)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ /main:KeepStoreRetiredPagesHarness ('/out:' + $exe) /reference:System.dll /reference:System.Web.dll $a (Join-Path $PSScriptRoot 'KeepStoreRetiredPagesHarness.vb') 2>&1
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Fails = @(); Code = -1; Text = (@($out | Where-Object { [string]$_ -match 'error BC' }) -join ' ') } }
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    # PRINT-PAGE-RETIRE-1A: esito completo solo con exit 0 e ultima riga failures=0 (prima un crollo senza righe FAIL dava PASS).
    $fails = @($lines | Where-Object { $_ -like 'FAIL *' })
    if (($code -ne 0 -or $lines.Count -eq 0 -or $lines[$lines.Count - 1] -ne 'RETIRED_PAGES_UNIT failures=0') -and $fails.Count -eq 0) { $fails = @('FAIL esito incompleto (exit ' + $code + ', manca RETIRED_PAGES_UNIT failures=0)') }
    return [pscustomobject]@{ Compiled = $true; Fails = $fails; Code = $code; Lines = $lines }
}

function Get-SourceFailures($s) {
    $f = New-Object System.Collections.Generic.List[string]
    foreach ($p in $Retired) {
        if ($s[$p].Trim() -ne $PageDirective) { $f.Add('B1 ' + $p + ' deve essere la sola direttiva del ponte') }
        if (Test-Path -LiteralPath (Join-Path $repo ($p + '.vb'))) { $f.Add('B2 ' + $p + '.vb deve essere eliminato') }
    }
    if ($s.codebar.Trim() -ne $HandlerDirective) { $f.Add('B3 codebar.ashx deve essere la sola direttiva del gestore ritirato') }
    if (Test-Path -LiteralPath (Join-Path $repo 'App_Code\articolix_fix.vb')) { $f.Add('B4 App_Code\articolix_fix.vb deve essere eliminato') }
    $pr = [regex]::Match($s.core, '(?s)Public Overrides Sub ProcessRequest\(.*?End Sub').Value
    if (-not $pr.Contains('WriteGone(context)') -or $s.core -match 'MyBase\.ProcessRequest') { $f.Add('B5 il ponte non chiama mai MyBase.ProcessRequest') }
    foreach ($g in @('r.StatusCode = 410', 'r.Cache.SetNoStore()', 'r.TrySkipIisCustomErrors = True', 'r.Clear()')) { if (-not $s.core.Contains($g)) { $f.Add('B6 il ponte deve contenere: ' + $g) } }
    if ($s.core -match '(?i)\.Request\b|MySql|Session|QueryString|Form\(') { $f.Add('B7 il ponte non legge la richiesta, la sessione ne il database') }
    if ($s.login -match '"(lastminute|wellcome)\.aspx"') { $f.Add('B8 le pagine ritirate non sono piu ammesse come ritorno dopo il login') }
    if ($s.login -notmatch '"vetrina_interna\.aspx"') { $f.Add('B9 vetrina_interna resta ammessa (non e ritirata)') }
    foreach ($n in @('articolix.aspx', 'click.aspx', 'diagnostic.aspx', 'export.aspx', 'export_csv.aspx', 'icecat.aspx', 'icecat_consult.aspx', 'soundmp3.aspx', 'xml_banner.aspx')) { if (-not $s.ret.Contains('"' + $n + '"')) { $f.Add('B10 esclusione difensiva tenuta in StorefrontReturnUrlPolicy: ' + $n) } }
    foreach ($k in $Kept) {
        $kp = Join-Path $repo $k
        if (-not (Test-Path -LiteralPath $kp) -or -not (Test-Path -LiteralPath ($kp + '.vb')) -or ([IO.File]::ReadAllText($kp) -match 'KeepStoreRetiredPage')) { $f.Add('B11 ' + $k + ' ha un chiamante e NON va ritirata in questo task') }
    }
    return $f
}

try {
    Write-Host '(A) prova unitaria del ponte'
    $r = Run-Unit $src.core
    if (-not $r.Compiled) { Add-Failure ('A0 compila: ' + $r.Text) } elseif ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) } } else { Write-Host ('  ok   A1 casi unitari: ' + @($r.Lines | Where-Object { $_ -like 'ok *' }).Count) }
    Write-Host '(B) sorgente'
    $sf = @(Get-SourceFailures $src); foreach ($x in $sf) { Add-Failure $x }; if ($sf.Count -eq 0) { Write-Host '  ok   B controlli sul sorgente' }

    $mutants = @(
        @('stato-404', 'core', 'r.StatusCode = 410', 'r.StatusCode = 404'),
        @('stato-200', 'core', ('        r.StatusCode = 410' + [char]10), ''),
        @('ciclo-pagina-avviato', 'core', ('        WriteGone(context)' + [char]10 + '    End Sub'), ('        WriteGone(context)' + [char]10 + '        MyBase.ProcessRequest(context)' + [char]10 + '    End Sub')),
        @('eco-della-richiesta', 'core', 'r.Write(GoneText)', 'r.Write(GoneText & context.Request.RawUrl)'),
        @('redirect-alla-home', 'core', 'r.Write(GoneText)', 'r.Redirect("/default.aspx", False)'),
        @('risposta-in-cache', 'core', ('        r.Cache.SetNoStore()' + [char]10), ''),
        @('testo-html', 'core', 'r.ContentType = "text/plain"', 'r.ContentType = "text/html"'),
        @('gestore-senza-ponte', 'core', ('        KeepStoreRetiredPage.WriteGone(context)' + [char]10), ''),
        @('pagina-col-vecchio-code-behind', 'lastminute.aspx', 'Inherits="KeepStoreRetiredPage"', 'CodeFile="lastminute.aspx.vb" Inherits="lastminute"'),
        @('pagina-col-master', 'diagnostic.aspx', 'AutoEventWireup="false"', 'MasterPageFile="~/Page.master" AutoEventWireup="false"'),
        @('gestore-col-vecchio-codice', 'codebar', 'Class="KeepStoreRetiredHandler"', 'Class="codebar"'),
        @('ammissione-rimessa', 'login', '"vetrina_interna.aspx"', ('"wellcome.aspx",' + [char]10 + '        "vetrina_interna.aspx"')),
        @('esclusione-tolta', 'ret', '"diagnostic.aspx",', ''),
        @('esclusione-vecchio-export-tolta', 'ret', '"export.aspx",', ''),
        @('vecchio-export-riaperto', 'export.aspx', 'Inherits="KeepStoreRetiredPage"', 'CodeFile="export.aspx.vb" Inherits="export"')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(C) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $cur = @{}; foreach ($k in $src.Keys) { $cur[$k] = $src[$k] }
            if (-not $cur[$m[1]].Contains($m[2])) { Add-Failure ('mutante ' + $m[0] + ': testo non trovato'); continue }
            $cur[$m[1]] = $cur[$m[1]].Replace($m[2], $m[3])
            $dead = (@(Get-SourceFailures $cur).Count -gt 0)
            if (-not $dead -and $m[1] -eq 'core') {
                $mr = Run-Unit $cur.core
                if (-not $mr.Compiled) { Add-Failure ('mutante ' + $m[0] + ' non compila (uccisione falsa): ' + $mr.Text); continue }
                $dead = ($mr.Fails.Count -gt 0 -or $mr.Code -ne 0)
            }
            if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso') } else { Add-Failure ('mutante ' + $m[0] + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($failures.Count -gt 0) { Write-Host ('RETIRED_PAGES FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'RETIRED_PAGES PASS'
