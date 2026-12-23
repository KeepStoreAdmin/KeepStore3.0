[CmdletBinding()]
param(
    # Prova HTTP sul sito del LAB (solo richieste di lettura: nessuna scrittura nel database).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
)

# SITE-ERROR-STATUS-1A (richiesta PO 23/12/2026 "Si, correggi": le pagine inesistenti rispondevano 200 invece di 404).
# Prima (stable c83e5d61): customErrors con redirectMode ResponseRewrite verso FileNotFound.htm restituiva la pagina con stato
# 200 (produzione), o un 302 verso la pagina (LAB), per ogni .aspx/.ashx inesistente. Ora: Application_Error di Global.asax
# scrive FileNotFound.htm con il 404 vero (KeepStoreErrorResponse.TryWrite). Solo i 404: 403, 400 e 500 restano come prima
# (ClearError toglierebbe l'evento 1309 del registro, unica traccia degli errori in produzione).
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Get-Between([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}

# --- Sorgente ---
$g = [IO.File]::ReadAllText((Join-Path $repoRoot 'Global.asax')) -replace "`r`n", "`n"
$appError = Get-Between $g 'Sub Application_Error(' 'End Sub'
Check ($appError -ne '') 'S01 Application_Error presente'
$iMac = $appError.IndexOf('IsViewStateMacError(ex)')
$iNew = $appError.IndexOf('KeepStoreErrorResponse.TryWrite(Context, ')
$iPost = $appError.IndexOf('If Not String.Equals(Request.HttpMethod, "POST"')
Check ($iMac -ge 0) 'S02 ramo ViewState MAC presente'
Check ($iNew -ge 0) 'S03 Application_Error chiama KeepStoreErrorResponse.TryWrite'
Check ($iNew -ge 0 -and $iPost -gt $iNew) 'S04 il 404 si gestisce prima dell uscita per i non-POST'
Check ($appError -match 'Server\.GetLastError\(\)') 'S05 errore letto da Server.GetLastError'

$helper = Join-Path $repoRoot 'App_Code\KeepStoreErrorResponse.vb'
$c = if (Test-Path -LiteralPath $helper) { [IO.File]::ReadAllText($helper) -replace "`r`n", "`n" } else { '' }
Check ($c -ne '') 'S09 App_Code/KeepStoreErrorResponse.vb presente'
Check ($c -match 'IsCustomErrorEnabled') 'S10 guardiano IsCustomErrorEnabled'
Check ($c -match 'HeadersWritten') 'S11 guardia HeadersWritten'
$iHw = $c.IndexOf('HeadersWritten'); $iCe = $c.IndexOf('ClearError()')
Check ($iHw -ge 0 -and $iCe -gt $iHw) 'S12 HeadersWritten controllato prima di ClearError'
Check ($c -match 'GetHttpCode\(\) = 404') 'S13 solo i 404'
Check ($c -match 'FileNotFound\.htm') 'S14 corpo FileNotFound.htm'
Check ($c -notmatch 'InternalError|NoAccess|GenericErrorPage') 'S15 nessun altro codice preso in carico'
Check ($c -match 'TrySkipIisCustomErrors = True') 'S16 TrySkipIisCustomErrors'
Check ($c -match 'RedirectLocation = Nothing') 'S17 nessuna Location residua'
Check ($c -match 'SuppressFormsAuthenticationRedirect = True') 'S18 nessun redirect di Forms'
Check ($c -match 'CompleteRequest\(\)') 'S19 CompleteRequest'
Check ($c -notmatch '\.Message|\.ToString\(\)|StackTrace') 'S20 nessun dettaglio dell eccezione nella risposta'

# --- Regole compilate ---
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
if ($c -eq '') { $failures.Add('C00 nessuna regola da compilare') } elseif (Test-Path -LiteralPath $vbc) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-errstatus-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $dll = Join-Path $tmp 'e.dll'
        $o = & $vbc /nologo /target:library /r:System.Web.dll ('/out:' + $dll) $helper 2>&1
        Check ($LASTEXITCODE -eq 0) ('C00 compilazione di KeepStoreErrorResponse.vb ' + (($o | Select-Object -First 3) -join ' '))
        if ($LASTEXITCODE -eq 0) {
            Add-Type -AssemblyName System.Web
            $t = [Reflection.Assembly]::LoadFile($dll).GetType('KeepStoreErrorResponse')
            $m = $t.GetMethod('IsMissingResource')
            $cases = @(
                @('C01 HttpException 404', (New-Object Web.HttpException(404, 'x')), $true),
                @('C02 HttpException 500', (New-Object Web.HttpException(500, 'x')), $false),
                @('C03 HttpException 403', (New-Object Web.HttpException(403, 'x')), $false),
                @('C04 HttpException 400', (New-Object Web.HttpException(400, 'x')), $false),
                @('C05 eccezione comune', (New-Object InvalidOperationException('x')), $false),
                @('C06 nessuna eccezione', $null, $false),
                @('C07 404 dentro HttpUnhandledException', (New-Object Web.HttpUnhandledException('x', (New-Object Web.HttpException(404, 'x')))), $true),
                @('C08 errore comune dentro HttpUnhandledException', (New-Object Web.HttpUnhandledException('x', (New-Object InvalidOperationException('x')))), $false))
            foreach ($k in $cases) {
                $arg = $null
                if ($null -ne $k[1]) { $arg = [Exception]($k[1].psobject.BaseObject) }
                $r = [bool]$m.Invoke($null, [object[]]@($arg))
                Check ($r -eq $k[2]) ($k[0] + ' -> ' + $k[2] + ' (avuto ' + $r + ')')
            }
        }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
} else { $failures.Add('C00 vbc.exe non trovato') }

# --- LAB HTTP ---
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    if (-not (Enter-LabSiteTest -SiteRoot $SitePath)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-errstatus-http-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    function Invoke-Curl([string]$url, [string[]]$extra) {
        $hostName = ([uri]$url).Host
        $out = Join-Path $tmp ('r' + [guid]::NewGuid().ToString('N'))
        $hdr = $out + '.h'
        $code = (& curl.exe --noproxy '*' -s -k --max-time 180 --resolve ($hostName + ':18843:127.0.0.1') -H 'Accept-Encoding: gzip' -D $hdr -o $out -w '%{http_code}' @extra $url) -join ''
        $body = if (Test-Path -LiteralPath $out) { [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8) } else { '' }
        $h = if (Test-Path -LiteralPath $hdr) { [IO.File]::ReadAllText($hdr) } else { '' }
        return [pscustomobject]@{ Code = $code; Body = $body; Headers = $h }
    }
    try {
        $n = [guid]::NewGuid().ToString('N').Substring(0, 10)
        $r = Invoke-Curl ($BaseUrl + 'ks-inesistente-' + $n + '.aspx') @()
        Check ($r.Code -eq '404') ('L01 pagina .aspx inesistente 404 (avuto ' + $r.Code + ')')
        Check ($r.Body -match 'Pagina non trovata \(404\)') 'L02 corpo = FileNotFound.htm'
        Check ($r.Headers -notmatch '(?im)^Location:') 'L03 nessun redirect'
        Check ($r.Body -notmatch '(?i)HttpException|stack|\.vb:') 'L04 nessun dettaglio dell errore'
        Check ($r.Headers -notmatch '(?im)^Content-Encoding:') 'L05 404 senza compressione'
        Check ($r.Headers -match '(?im)^X-Robots-Tag:.*noindex') 'L06 404 con noindex'
        Check ($r.Headers -match '(?im)^Content-Type:\s*text/html') 'L07 404 text/html'
        $r = Invoke-Curl ($BaseUrl + 'ks-inesistente-' + $n + '.aspx') @('-I')
        Check ($r.Code -eq '404') ('L08 HEAD 404 (avuto ' + $r.Code + ')')
        $r = Invoke-Curl ($BaseUrl + 'ks-inesistente-' + $n + '.ashx') @()
        Check ($r.Code -eq '404' -and $r.Body -match 'Pagina non trovata \(404\)') ('L09 .ashx inesistente 404 (avuto ' + $r.Code + ')')
        $r = Invoke-Curl ($BaseUrl + 'Default.aspx') @()
        Check ($r.Code -eq '200') ('L10 HOME 200 (avuto ' + $r.Code + ')')
        $r = Invoke-Curl ($BaseUrl + 'articolo.aspx?id=999999999') @()
        Check ($r.Code -eq '404') ('L11 articolo inesistente 404 invariato (avuto ' + $r.Code + ')')
        $r = Invoke-Curl ($BaseUrl + 'wellcome.aspx') @()
        Check ($r.Code -eq '410') ('L12 pagina ritirata 410 invariata (avuto ' + $r.Code + ')')
        $r = Invoke-Curl ($BaseUrl + 'ks-inesistente-' + $n + '.png') @()
        Check ($r.Code -eq '404') ('L13 file statico inesistente 404 invariato (avuto ' + $r.Code + ')')
        # Errori diversi dal 404 fuori perimetro: non devono diventare 404 ne 200.
        $r = Invoke-Curl ($BaseUrl + 'Default.aspx?__VIEWSTATE=ksfalso' + $n) @()
        Check ($r.Code -ne '404' -and $r.Code -ne '200') ('L14 errore interno non diventa 404 ne 200 (avuto ' + $r.Code + ')')
        $r = Invoke-Curl ($BaseUrl + 'ks%3Cx' + $n + '.aspx') @()
        Check ($r.Code -ne '404' -and $r.Code -ne '200') ('L15 richiesta non valida non diventa 404 ne 200 (avuto ' + $r.Code + ')')
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($failures.Count -eq 0) { Write-Output ('PASS ' + $passes); exit 0 }
foreach ($f in $failures) { Write-Output ('FAIL ' + $f) }
Write-Output ('PASS ' + $passes + ' FAIL ' + $failures.Count)
exit 1
