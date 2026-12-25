[CmdletBinding()]
param(
    # Carico breve sul sito del LAB (solo letture del catalogo, nessuna scrittura nel database).
    [switch]$Lab,
    [switch]$Mutants,
    [string]$SitePath = 'C:\Temp\KeepStoreRegOrderLab-20261025\site'
)

# CATALOG-LOAD-GUARD-1A (25/12/2026). Un'ondata di robot su articoli.aspx (circa 60 richieste al secondo) aveva riempito la coda e
# spento tre negozi. Ora il catalogo ha un tetto di pagine elaborate insieme; oltre, un 503 leggero che riprova da solo. Meta dei
# posti e riservata a chi ha gia una sessione; una sola sessione non supera la meta. HOME, scheda, carrello e ordini non sono contati.
# Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$script:failures = New-Object System.Collections.Generic.List[string]
$script:passes = 0
function Check([bool]$condition, [string]$code) { if ($condition) { $script:passes++ } else { $script:failures.Add($code) } }
function Read-Source([string]$rel) { $p = Join-Path $repoRoot $rel; if (Test-Path -LiteralPath $p) { return ([IO.File]::ReadAllText($p) -replace "`r`n", "`n") }; return '' }

$guardRel = 'App_Code\KeepStoreCatalogLoadGuard.vb'
$guard = Read-Source $guardRel
$global = Read-Source 'Global.asax'
$live = Read-Source 'Public\assets\keepstore\js\catalog-live.js'

# --- Sorgente ---
Check ($guard -ne '') 'S01 KeepStoreCatalogLoadGuard.vb presente'
Check ($global -match '(?s)Sub Application_PostResolveRequestCache\([^)]*\)\n\s*KeepStoreCatalogLoadGuard\.Enter\(Context\)\n\s*End Sub') 'S02 ingresso prima della sessione, dopo azienda e host canonico'
Check ($global -match '(?s)Sub Application_EndRequest\([^)]*\)\n\s*KeepStoreCatalogLoadGuard\.Leave\(Context\)\n\s*End Sub') 'S03 rilascio in EndRequest'
Check ($guard -match 'DisposeOnPipelineCompleted\(ticket\)') 'S04 rilascio di riserva a fine percorso'
Check ($guard -match '(?s)DisposeOnPipelineCompleted\(ticket\)\s*Catch\s*ticket\.Dispose\(\)') 'S05 posto restituito se la registrazione fallisce'
Check ($guard -match 'AppRelativeCurrentExecutionFilePath, "~/articoli\.aspx"') 'S06 confronto esatto della pagina'
Check ($guard -notmatch '\.Form\b|UserAgent|UserHostAddress|MySql') 'S07 nessun corpo letto, nessun dato della persona, nessun database'
Check ($global -match 'StatusCode >= 400 AndAlso Not KeepStoreCatalogLoadGuard\.IsRejected\(Context\)') 'S08 nessun noindex sul catalogo occupato'
Check ($live -match 'Retry-After' -and $live -match 'response\.status === 503') 'S09 i filtri senza ricarica aspettano prima di riprovare'
Check ([regex]::Matches($live, 'loadPatient\(').Count -eq 3) 'S10 attesa usata da navigazione e Indietro, non dal conteggio'

# --- Regole compilate ---
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$harness = @'
Imports System
Imports System.Collections.Generic
Imports System.Threading
Public Class KeepStoreStaySignedInWeb
    Public Shared Function SessionCookieName() As String
        Return "SID"
    End Function
End Class
Public Class KeepStoreLog
    Public Shared Sub Info(ByVal a As String, ByVal b As String)
    End Sub
End Class
Public Class Harness
    Private Shared Sub C(ByVal ok As Boolean, ByVal name As String)
        Console.WriteLine(If(ok, "OK ", "KO ") & name)
    End Sub
    Private Shared Function Take(ByVal g As KeepStoreCatalogLoadGate, ByVal key As String, ByVal n As Integer) As List(Of IDisposable)
        Dim r As New List(Of IDisposable)
        For i As Integer = 1 To n
            Dim t As IDisposable = g.TryEnter(key)
            If t IsNot Nothing Then r.Add(t)
        Next
        Return r
    End Function
    Public Shared Sub Main()
        Dim g As New KeepStoreCatalogLoadGate(8)
        Dim anon As List(Of IDisposable) = Take(g, "", 20)
        C(anon.Count = 4, "R01 visite nuove: meta dei posti")
        Dim a As List(Of IDisposable) = Take(g, "a", 20)
        C(a.Count = 4, "R02 posti riservati a chi ha una sessione")
        C(g.TryEnter("b") Is Nothing AndAlso g.Active = 8, "R03 mai oltre il totale")
        For Each t As IDisposable In anon : t.Dispose() : t.Dispose() : Next
        C(g.Active = 4, "R04 doppio rilascio conta una volta")
        C(g.TryEnter("a") Is Nothing, "R05 una sessione non supera la meta")
        Dim b As IDisposable = g.TryEnter("b")
        C(b IsNot Nothing, "R06 un'altra sessione entra")
        b.Dispose()
        For Each t As IDisposable In a : t.Dispose() : Next
        C(g.Active = 0 AndAlso g.ActiveSessions = 0, "R07 tutto torna a zero, nessuna chiave conservata")
        C(Take(g, Nothing, 20).Count = 4, "R08 sessione assente = visita nuova")

        Dim h As New KeepStoreCatalogLoadGate(6)
        Dim inside As Integer = 0, peak As Integer = 0, entered As Integer = 0
        Dim threads As New List(Of Thread)
        For n As Integer = 0 To 31
            Dim id As Integer = n
            Dim th As New Thread(Sub()
                                     For k As Integer = 1 To 400
                                         Dim t As IDisposable = h.TryEnter(If(id Mod 3 = 0, "", "s" & (id Mod 7)))
                                         If t Is Nothing Then Continue For
                                         Try
                                             Dim now As Integer = Interlocked.Increment(inside)
                                             Interlocked.Increment(entered)
                                             Dim seen As Integer = peak
                                             While now > seen
                                                 Interlocked.CompareExchange(peak, now, seen)
                                                 seen = peak
                                             End While
                                             Thread.SpinWait(2000)
                                             If k Mod 50 = 0 Then Throw New InvalidOperationException()
                                         Catch ex As InvalidOperationException
                                         Finally
                                             Interlocked.Decrement(inside)
                                             t.Dispose()
                                         End Try
                                     Next
                                 End Sub)
            threads.Add(th)
        Next
        For Each th As Thread In threads : th.Start() : Next
        For Each th As Thread In threads : th.Join() : Next
        C(peak <= 6 AndAlso peak >= 2 AndAlso entered > 100, "R09 32 thread: mai oltre 6 (picco " & peak & ")")
        C(h.Active = 0 AndAlso h.ActiveSessions = 0, "R10 posti a zero dopo thread ed eccezioni")

        C(KeepStoreCatalogLoadGuard.ResolveMax(Nothing, 8) = 8, "R11 predefinito: i core")
        C(KeepStoreCatalogLoadGuard.ResolveMax("", 2) = 6, "R12 minimo 6")
        C(KeepStoreCatalogLoadGuard.ResolveMax("abc", 8) = 8 AndAlso KeepStoreCatalogLoadGuard.ResolveMax("0", 8) = 8 AndAlso KeepStoreCatalogLoadGuard.ResolveMax("-3", 8) = 8 AndAlso KeepStoreCatalogLoadGuard.ResolveMax("9999", 8) = 8, "R13 valori non validi = predefinito")
        C(KeepStoreCatalogLoadGuard.ResolveMax("12", 8) = 12, "R14 valore scelto")
        C(KeepStoreCatalogLoadGuard.MustCount("GET", "") AndAlso KeepStoreCatalogLoadGuard.MustCount("HEAD", "x") AndAlso KeepStoreCatalogLoadGuard.MustCount("OPTIONS", "x"), "R15 GET, HEAD e altri metodi contati")
        C(Not KeepStoreCatalogLoadGuard.MustCount("POST", "x"), "R16 il POST di chi ha una sessione passa sempre")
        C(KeepStoreCatalogLoadGuard.MustCount("POST", ""), "R17 un POST senza sessione e contato")
        C(KeepStoreCatalogLoadGuard.ReadCookie("a=1; SID=abc; b=2", "SID") = "abc", "R18 sessione letta")
        C(KeepStoreCatalogLoadGuard.ReadCookie("SID=", "SID") = "" AndAlso KeepStoreCatalogLoadGuard.ReadCookie("XSID=abc", "SID") = "" AndAlso KeepStoreCatalogLoadGuard.ReadCookie(Nothing, "SID") = "" AndAlso KeepStoreCatalogLoadGuard.ReadCookie("SID=" & New String("a"c, 300), "SID") = "", "R19 sessione vuota, altro nome, assente o troppo lunga = visita nuova")
        Dim page As String = KeepStoreCatalogLoadGuard.BusyPage("/Default.aspx", 5)
        C(page.Contains("content=""5""") AndAlso page.Contains("href=""/Default.aspx""") AndAlso page.Length < 3000 AndAlso Not page.Contains("<script"), "R20 pagina leggera che riprova e porta alla HOME")
    End Sub
End Class
'@
function Invoke-Rules([string]$source) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-loadguard-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        [IO.File]::WriteAllText("$tmp\g.vb", $source); [IO.File]::WriteAllText("$tmp\h.vb", $harness)
        $o = & $vbc /nologo /optionstrict+ /target:exe /main:Harness /r:System.Web.dll /r:System.Configuration.dll "/out:$tmp\h.exe" "$tmp\g.vb" "$tmp\h.vb" 2>&1
        if ($LASTEXITCODE -ne 0) { return @('KO C00 compilazione ' + (($o | Select-Object -First 4) -join ' ')) }
        return @(& "$tmp\h.exe")
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($guard -eq '') { $script:failures.Add('C00 nessuna regola da compilare') } else {
    $lines = @(Invoke-Rules $guard)
    Check ($lines.Count -eq 20) ('C01 venti regole provate (avute ' + $lines.Count + ')')
    foreach ($l in $lines) { Check ($l.StartsWith('OK ')) $l }
}

if ($Mutants -and $guard -ne '') {
    $m = @(
        @('M1 un posto in piu', 'If _total >= _max Then', 'If _total > _max Then'),
        @('M2 visite nuove senza meta', 'If _anonymous >= _half Then', 'If _anonymous >= _max Then'),
        @('M3 sessione senza tetto', 'If held >= _half Then', 'If held >= _max Then'),
        @('M4 rilascio tolto', '_total -= 1', '_total -= 0'),
        @('M5 rilascio ripetibile', 'If Interlocked.Exchange(_released, 1) <> 0 Then Return', ''),
        @('M6 POST senza sessione libero', 'AndAlso session.Length > 0', ''))
    foreach ($k in $m) {
        if ([regex]::Matches($guard, [regex]::Escape($k[1])).Count -ne 1) { $script:failures.Add($k[0] + ' punto da cambiare non unico'); continue }
        $bad = @(Invoke-Rules ($guard.Replace($k[1], $k[2])) | Where-Object { $_.StartsWith('KO ') })
        Check ($bad.Count -gt 0 -and $bad[0] -notmatch 'C00') ($k[0] + ' scoperta')
    }
}

# --- LAB HTTP: carico breve ---
if ($Lab) {
    . (Join-Path $PSScriptRoot 'KeepStoreLabSiteGuard.ps1')
    $own = @($guardRel, 'Global.asax', 'articoli.aspx', 'Public\assets\keepstore\js\catalog-live.js')
    if (-not (Enter-LabSiteTest -OwnFiles $own -SiteRoot $SitePath)) { Write-Output 'FAIL L00 sito LAB non disponibile o non allineato'; exit 1 }
    $before = @{}
    foreach ($f in $own) { $p = Join-Path $SitePath $f; $before[$f] = $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllBytes($p) } else { $null }) }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-loadguard-http-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $site = 'https://www.taikun.it:18843'
    $common = @('--noproxy', '*', '-s', '-k', '--max-time', '90', '--resolve', 'www.taikun.it:18843:127.0.0.1')
    function Get-Page([string]$path, [string[]]$extra) {
        $n = Join-Path $tmp ([guid]::NewGuid().ToString('N'))
        $code = (& curl.exe @common -D "$n.h" -o "$n.b" -w '%{http_code}' @extra ($site + $path)) -join ''
        $h = $(if (Test-Path -LiteralPath "$n.h") { [IO.File]::ReadAllText("$n.h") } else { '' })
        $b = $(if (Test-Path -LiteralPath "$n.b") { [IO.File]::ReadAllText("$n.b") } else { '' })
        return [pscustomobject]@{ Code = $code; Headers = $h; Body = $b }
    }
    function Start-Load([int]$count, [string]$tag, [string]$cookie) {
        $cfg = New-Object Text.StringBuilder
        for ($i = 1; $i -le $count; $i++) {
            if ($i -gt 1) { [void]$cfg.AppendLine('next') }
            [void]$cfg.AppendLine('url = "' + $site + '/articoli.aspx?pg=' + (($i % 9) + 1) + '"')
            [void]$cfg.AppendLine('output = "' + ($tmp -replace '\\', '/') + '/' + $tag + $i + '.b"')
            [void]$cfg.AppendLine('dump-header = "' + ($tmp -replace '\\', '/') + '/' + $tag + $i + '.h"')
            [void]$cfg.AppendLine('silent'); [void]$cfg.AppendLine('insecure'); [void]$cfg.AppendLine('noproxy = "*"'); [void]$cfg.AppendLine('max-time = 90')
            [void]$cfg.AppendLine('resolve = "www.taikun.it:18843:127.0.0.1"'); [void]$cfg.AppendLine('http1.1')
            if ($cookie -ne '') { [void]$cfg.AppendLine('header = "Cookie: ' + $cookie + '"') }
        }
        [IO.File]::WriteAllText("$tmp\$tag.cfg", $cfg.ToString())
        return Start-Process -FilePath 'curl.exe' -ArgumentList @('--parallel', '--parallel-immediate', '--parallel-max', "$count", '-K', "`"$tmp\$tag.cfg`"") -PassThru -WindowStyle Hidden
    }
    function Get-Codes([string]$tag, [int]$count) {
        $r = @(); for ($i = 1; $i -le $count; $i++) { $p = "$tmp\$tag$i.h"; if ((Test-Path -LiteralPath $p) -and ([IO.File]::ReadAllText($p) -match '^HTTP/\S+ (\d+)')) { $r += [pscustomobject]@{ Code = $matches[1]; I = $i } } }
        return $r
    }
    try {
        foreach ($f in $own) { $p = Join-Path $SitePath $f; [IO.File]::WriteAllBytes($p, [IO.File]::ReadAllBytes((Join-Path $repoRoot $f))) }
        $ok = 0; for ($i = 0; $i -lt 25 -and $ok -lt 2; $i++) { if ((Get-Page '/articoli.aspx' @()).Code -eq '200') { $ok++ } else { $ok = 0; Start-Sleep -Seconds 2 } }
        Check ($ok -eq 2) 'L01 catalogo 200 a sito scarico'
        [void](Get-Page '/' @()); [void](Get-Page '/carrello.aspx' @())
        $first = Get-Page '/' @()
        $cookie = $(if ($first.Headers -match '(?im)^Set-Cookie:\s*([^=;\s]*Session[^=;\s]*=[^;\s]+)') { $matches[1] } else { '' })
        Check ($cookie -ne '') 'L02 la HOME da una sessione'
        $load = Start-Load 40 'n' ''
        if (-not $load.WaitForExit(100000)) { $load.Kill() }
        $codes = @(Get-Codes 'n' 40)
        $busy = @($codes | Where-Object { $_.Code -eq '503' }); $good = @($codes | Where-Object { $_.Code -eq '200' })
        Write-Output ('INFO 40 visite nuove insieme: 200=' + $good.Count + ' 503=' + $busy.Count)
        Check ($codes.Count -eq 40 -and $busy.Count -gt 0 -and $good.Count -ge 3 -and ($busy.Count + $good.Count) -eq 40) 'L03 oltre il tetto 503, dentro 200, nessun altro esito'
        # Ondata continua di 32 richieste insieme: le altre pagine e chi ha una sessione devono restare serviti per tutta la durata.
        $wave = Start-Process -FilePath 'curl.exe' -ArgumentList @('--parallel', '--parallel-immediate', '--parallel-max', '32', '-s', '-k', '--noproxy', '"*"', '--max-time', '30', '--resolve', 'www.taikun.it:18843:127.0.0.1', '-o', 'NUL', "`"$site/articoli.aspx?pg=[1-60000]`"") -PassThru -WindowStyle Hidden
        try {
            Start-Sleep -Milliseconds 1500
            $bad = @(); $slow = 0
            for ($i = 0; $i -lt 4; $i++) {
                foreach ($path in @('/', '/carrello.aspx', '/articoli.aspx?pg=2')) {
                    $w = [Diagnostics.Stopwatch]::StartNew(); $r = Get-Page $path @('-H', "Cookie: $cookie")
                    if ($w.ElapsedMilliseconds -gt $slow) { $slow = $w.ElapsedMilliseconds }
                    if ($r.Code -ne '200') { $bad += ($path + ' ' + $r.Code) }
                }
            }
            $running = -not $wave.HasExited
        } finally { if (-not $wave.HasExited) { $wave.Kill() } }
        Write-Output ('INFO ondata continua attiva fino alla fine: ' + $running + '; pagina piu lenta fra HOME, carrello e catalogo con sessione: ' + $slow + ' ms')
        Check $running 'L04 ondata ancora attiva durante tutte le prove'
        Check ($bad.Count -eq 0) ('L05 HOME, carrello e catalogo di chi ha una sessione sempre 200 ' + ($bad -join ', '))
        if ($busy.Count -gt 0) {
            $h = [IO.File]::ReadAllText("$tmp\n$($busy[0].I).h"); $b = [IO.File]::ReadAllText("$tmp\n$($busy[0].I).b")
            Check ($h -match '(?im)^Retry-After: [1-9]' -and $h -match '(?im)^X-KeepStore-Load: catalog-busy' -and $h -match '(?im)^Cache-Control:.*no-store') 'L06 intestazioni del 503'
            Check ($h -notmatch '(?im)^X-Robots-Tag' -and $h -notmatch '(?im)^Set-Cookie:.*Session') 'L07 503 senza noindex e senza sessione'
            Check ($b -match 'http-equiv="refresh"' -and $b.Length -lt 3000) 'L08 pagina leggera'
        }
        $same = Start-Load 16 's' $cookie
        Start-Sleep -Milliseconds 350
        $other = Get-Page '/articoli.aspx?pg=3' @()
        if (-not $same.WaitForExit(100000)) { $same.Kill() }
        $sc = @(Get-Codes 's' 16)
        Check (@($sc | Where-Object { $_.Code -eq '503' }).Count -gt 0 -and $other.Code -eq '200') ('L09 una sola sessione non chiude il catalogo agli altri (' + $other.Code + ')')
        $after = 0; for ($i = 0; $i -lt 6; $i++) { if ((Get-Page '/articoli.aspx?pg=4' @()).Code -eq '200') { $after++ } }
        Check ($after -eq 6) 'L10 dopo il carico il catalogo e aperto'
        $rest = Start-Load 4 'r' ''; if (-not $rest.WaitForExit(60000)) { $rest.Kill() }
        Check (@(Get-Codes 'r' 4 | Where-Object { $_.Code -eq '200' }).Count -ge 3) 'L11 tutti i posti sono tornati liberi'
        Check ((Get-Page '/articolix.aspx?x=1' @()).Headers -notmatch 'X-KeepStore-Load') 'L12 altre pagine non toccate'
    } finally {
        foreach ($f in $own) { $p = Join-Path $SitePath $f; if ($null -eq $before[$f]) { Remove-Item -LiteralPath $p -ErrorAction SilentlyContinue } else { [IO.File]::WriteAllBytes($p, $before[$f]) } }
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

foreach ($f in $script:failures) { Write-Output ('FAIL ' + $f) }
Write-Output ('PASS ' + $script:passes + ' FAIL ' + $script:failures.Count)
if ($script:failures.Count) { Write-Output 'CATALOG_LOAD_GUARD_FAIL'; exit 1 }
Write-Output 'CATALOG_LOAD_GUARD_PASS'; exit 0
