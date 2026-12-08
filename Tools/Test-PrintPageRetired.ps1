[CmdletBinding()]
param([switch]$SkipMutants, [switch]$Lab)

# PRINT-PAGE-RETIRE-1A - versione stampabile ritirata (decisione del PO 08/12/2026: "Ritirarla"). vers_stampabile.aspx e art_stampabile.aspx sono una sola
# direttiva sul ponte App_Code\KeepStoreRetiredProductPage.vb: GET/HEAD 301 e altri metodi 303 verso /articolo.aspx?id=N (solo l'id della query, letto
# senza validazione, un solo valore intero positivo; TCid e altri parametri non passano), altrimenti 410 come le altre pagine ritirate.
# (A) prova unitaria (funzioni pure + HttpContext finto). (B) controlli sul sorgente. (C) mutanti. (-Lab) prova HTTP sul sito LAB, senza redirect e senza
# cookie. Limite: con --resolve 127.0.0.1 la richiesta e locale, Global.asax salta azienda, 421 e canonico (prova del solo gestore).
# Nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { $p = Join-Path $repo $rel; if (-not (Test-Path -LiteralPath $p)) { return '' }; return ([IO.File]::ReadAllText($p, $utf8)).Replace("`r`n", "`n").TrimStart([char]0xFEFF) }

$Pages = @('vers_stampabile.aspx', 'art_stampabile.aspx')
$Directive = '<%@ Page Language="VB" AutoEventWireup="false" EnableSessionState="false" Inherits="KeepStoreRetiredProductPage" %>'
$src = @{ gone = (Read-Repo 'App_Code\KeepStoreRetiredPage.vb'); prod = (Read-Repo 'App_Code\KeepStoreRetiredProductPage.vb'); ret = (Read-Repo 'App_Code\StorefrontReturnUrlPolicy.vb') }
foreach ($p in $Pages) { $src[$p] = Read-Repo $p }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsPrintRetired-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

# Esito: Compiled, Fails (righe FAIL), Ok (esito completo e pulito: exit 0, nessun FAIL, ultima riga failures=0).
function Run-Unit([string]$prod) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreRetiredPage.vb'; [IO.File]::WriteAllText($a, $src.gone, $utf8)
    $b = Join-Path $dir 'KeepStoreRetiredProductPage.vb'; [IO.File]::WriteAllText($b, $prod, $utf8)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ /main:KeepStoreRetiredProductPageHarness ('/out:' + $exe) /reference:System.dll /reference:System.Web.dll $a $b (Join-Path $PSScriptRoot 'KeepStoreRetiredProductPageHarness.vb') 2>&1
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Ok = $false; Fails = @(); Lines = @(); Code = -1; Text = (@($out | Where-Object { [string]$_ -match 'error BC' }) -join ' ') } }
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    $fails = @($lines | Where-Object { $_ -like 'FAIL *' })
    $ok = ($code -eq 0) -and ($fails.Count -eq 0) -and ($lines.Count -gt 0) -and ($lines[$lines.Count - 1] -eq 'PRINT_PAGE_UNIT failures=0')
    return [pscustomobject]@{ Compiled = $true; Ok = $ok; Fails = $fails; Lines = $lines; Code = $code; Text = '' }
}

function Get-SourceFailures($s) {
    $f = New-Object System.Collections.Generic.List[string]
    if ($s.prod -eq '') { $f.Add('B0 manca App_Code\KeepStoreRetiredProductPage.vb'); return $f }
    foreach ($p in $Pages) {
        if ($s[$p].Trim() -ne $Directive) { $f.Add('B1 ' + $p + ' deve essere la sola direttiva del ponte, senza sessione') }
        if (Test-Path -LiteralPath (Join-Path $repo ($p + '.vb'))) { $f.Add('B2 ' + $p + '.vb deve essere eliminato') }
    }
    $code = (($s.prod -split "`n") | Where-Object { $_ -notmatch "^\s*'" }) -join "`n"
    $pr = [regex]::Match($code, '(?s)Public Overrides Sub ProcessRequest\(.*?End Sub').Value
    if ($pr -eq '' -or $code -match 'MyBase\.ProcessRequest') { $f.Add('B3 il ponte sovrascrive ProcessRequest e non chiama mai MyBase.ProcessRequest') }
    if ($code -match '(?i)\bSession\b|MySql|\.Form\b|\.Params\b|\bRequest\(|\.Cookies\b|ServerVariables') { $f.Add('B4 il ponte non legge sessione, database, corpo, cookie o Params') }
    $reads = [regex]::Matches($code, '(?i)QueryString')
    if ($reads.Count -ne 1 -or $code -notmatch 'Request\.Unvalidated\.QueryString\.GetValues\("id"\)') { $f.Add('B5 una sola lettura della query: Request.Unvalidated.QueryString.GetValues("id")') }
    if ($code -notmatch 'KeepStoreRetiredPage\.WriteGone\(context\)') { $f.Add('B6 id non valido: stesso 410 delle pagine ritirate') }
    if ($code -match '(?i)TCid') { $f.Add('B7 TCid non passa alla scheda (la vecchia pagina non lo usava)') }
    if (-not $s.ret.Contains('"vers_stampabile.aspx"')) { $f.Add('B8 vers_stampabile.aspx resta esclusa come ritorno in StorefrontReturnUrlPolicy') }
    return $f
}

try {
    Write-Host '(A) prova unitaria del ponte'
    if ($src.prod -eq '') { Add-Failure 'A0 manca App_Code\KeepStoreRetiredProductPage.vb' }
    else {
        $r = Run-Unit $src.prod
        if (-not $r.Compiled) { Add-Failure ('A0 compila: ' + $r.Text) }
        elseif (-not $r.Ok) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) }; if ($r.Fails.Count -eq 0) { Add-Failure ('A1 esito incompleto (exit ' + $r.Code + ', manca PRINT_PAGE_UNIT failures=0)') } }
        else { Write-Host ('  ok   A1 casi unitari: ' + @($r.Lines | Where-Object { $_ -like 'ok *' }).Count) }
    }
    Write-Host '(B) sorgente'
    $sf = @(Get-SourceFailures $src); foreach ($x in $sf) { Add-Failure $x }; if ($sf.Count -eq 0) { Write-Host '  ok   B controlli sul sorgente' }

    $mutants = @(
        @('id-doppio-accettato', 'prod', 'ids.Length <> 1', 'ids.Length < 1'),
        @('id-12abc-accettato', 'prod', 'NumberStyles.None', 'NumberStyles.Integer Or NumberStyles.AllowTrailingWhite'),
        @('id-zero-accettato', 'prod', 'OrElse id <= 0 Then', 'OrElse id < 0 Then'),
        @('post-301', 'prod', 'Return If(permanent, 301, 303)', 'Return 301'),
        @('percorso-doppia-barra', 'prod', 'Return "/" & root.Trim("/"c) & "/" & ProductPage', 'Return root & "/" & ProductPage'),
        @('radice-doppia-barra', 'prod', 'If String.IsNullOrWhiteSpace(root) OrElse root = "/" Then Return "/" & ProductPage', 'If String.IsNullOrWhiteSpace(root) Then Return "/" & ProductPage'),
        @('ciclo-pagina-avviato', 'prod', ('        WriteResponse(context, target)' + [char]10 + '    End Sub'), ('        WriteResponse(context, target)' + [char]10 + '        MyBase.ProcessRequest(context)' + [char]10 + '    End Sub')),
        @('lettura-validata', 'prod', 'Request.Unvalidated.QueryString.GetValues("id")', 'Request.QueryString.GetValues("id")'),
        @('corpo-non-soppresso', 'prod', 'r.SuppressContent = True', 'r.Write("redirect")'),
        @('pagina-con-sessione', 'vers_stampabile.aspx', ' EnableSessionState="false"', ''),
        @('pagina-col-vecchio-code-behind', 'art_stampabile.aspx', 'Inherits="KeepStoreRetiredProductPage"', 'CodeFile="art_stampabile.aspx.vb" Inherits="art_stampabile"')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(C) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $cur = @{}; foreach ($k in $src.Keys) { $cur[$k] = $src[$k] }
            if (-not $cur[$m[1]].Contains($m[2])) { Add-Failure ('mutante ' + $m[0] + ': testo non trovato'); continue }
            $cur[$m[1]] = $cur[$m[1]].Replace($m[2], $m[3])
            $how = ''
            if (@(Get-SourceFailures $cur).Count -gt 0) { $how = 'sorgente' }
            if ($m[1] -eq 'prod') {
                $mr = Run-Unit $cur.prod
                if (-not $mr.Compiled) { Add-Failure ('mutante ' + $m[0] + ' non compila (uccisione falsa): ' + $mr.Text); continue }
                if (-not $mr.Ok) { $how = ($how + ' comportamento').Trim() }
            }
            if ($how -ne '') { $killed++; Write-Host ('  ok   mutante ' + $m[0] + ' ucciso (' + $how + ')') } else { Add-Failure ('mutante ' + $m[0] + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }

    if ($Lab -and $failures.Count -eq 0) {
        Write-Host '(L) prova HTTP sul sito LAB'
        . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
        if (-not (Enter-LabSiteTest)) { Add-Failure 'L00 sito LAB non disponibile o non allineato' }
        else {
            $base = 'https://www.taikun.it:18843'
            function Invoke-Raw([string]$method, [string]$path, [string]$postData = '') {
                $hdr = Join-Path $tmp ('h' + [Guid]::NewGuid().ToString('N') + '.txt'); $out = Join-Path $tmp ('b' + [Guid]::NewGuid().ToString('N') + '.txt')
                $a = @('--noproxy', '*', '-s', '--max-time', '120', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-D', $hdr, '-o', $out, '-w', '%{http_code}')
                if ($method -eq 'HEAD') { $a += @('-I') }
                elseif ($method -ne 'GET') { $a += @('-X', $method, '--data', $postData, '-H', 'Content-Type: application/x-www-form-urlencoded') }
                $a += ($base + $path)
                $code = (& curl.exe @a) -join ''
                $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
                $loc = ''; $mm = [regex]::Match($h, '(?im)^Location:\s*(\S+)'); if ($mm.Success) { $loc = $mm.Groups[1].Value }
                $body = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out) } else { '' }
                return @{ Status = [int]$code; Location = $loc; Cookie = ($h -match '(?im)^Set-Cookie:'); Body = $body }
            }
            $dest = '/articolo.aspx?id=20063'
            $vs = '__VIEWSTATE=ZmFsc28%3D&__EVENTTARGET=legacy'
            # (metodo, query, corpo, stato atteso, Location attesa)
            $cases = @(
                @('GET', '?id=20063', '', 301, $dest),
                @('HEAD', '?id=20063', '', 301, $dest),
                @('GET', '?id=20063&TCid=5', '', 301, $dest),
                @('GET', '?ID=20063', '', 301, $dest),
                @('GET', '?id=20063&x=%3Cscript%3E', '', 301, $dest),
                @('POST', '?id=20063', '__EVENTTARGET=legacy', 303, $dest),
                @('POST', '?id=20063', $vs, 303, $dest),
                @('POST', '', 'id=20063', 410, ''),
                @('GET', '', '', 410, ''),
                @('GET', '?id=0', '', 410, ''),
                @('GET', '?id=12abc', '', 410, ''),
                @('GET', '?id=20063&id=20063', '', 410, ''),
                @('GET', '?id=%3Cscript%3E', '', 410, '')
            )
            foreach ($p in $Pages) {
                foreach ($c in $cases) {
                    $r = Invoke-Raw $c[0] ('/' + $p + $c[1]) $c[2]
                    # Con curl -I le intestazioni finiscono anche nel file del corpo: per HEAD il corpo non si controlla.
                    $bodyOk = if ($c[0] -eq 'HEAD') { $true } elseif ($c[3] -eq 410) { $r.Body -eq 'Pagina non piu disponibile' } else { $r.Body.Length -eq 0 }
                    $ok = ($r.Status -eq $c[3]) -and ($r.Location -ceq $c[4]) -and (-not $r.Cookie) -and $bodyOk
                    $name = ('L ' + $p + ' ' + $c[0] + ' ' + $c[1] + ' [' + $c[2] + '] -> ' + $c[3] + ' ' + $c[4] + ' (visto ' + $r.Status + ' ' + $r.Location + $(if ($r.Cookie) { ' COOKIE' } else { '' }) + ')')
                    if ($ok) { Write-Host ('  ok   ' + $name) } else { Add-Failure $name }
                }
            }
            $pdp = Invoke-Raw 'GET' $dest
            if ($pdp.Status -eq 200) { Write-Host '  ok   L la destinazione /articolo.aspx?id=20063 risponde 200' } else { Add-Failure ('L la destinazione risponde ' + $pdp.Status) }
        }
    }
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($failures.Count -gt 0) { Write-Host ('PRINT_PAGE_RETIRED FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'PRINT_PAGE_RETIRED PASS'
