[CmdletBinding()]
param()

# SITE-LOGIN-SINGLE-RUN-1A. Il tasto dell'accesso deve essere collegato al suo codice UNA volta sola: con due collegamenti (OnClick nella pagina
# e Handles nel codice) il codice dell'accesso girava due volte per clic. Prova sui sorgenti; il comportamento lo prova Test-LoginSessionRenew
# (R18, R19, R22, R23) sul sito LAB. Solo ASCII.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$bad = New-Object Collections.Generic.List[string]
function Read-Source([string]$text) {
    $page = [IO.File]::ReadAllText((Join-Path $root 'login.aspx'))
    $n = [regex]::Matches($page, 'OnClick="btnLogin_Click"').Count + [regex]::Matches($text, '(?im)^[^''\r\n]*\bHandles\s+btnLogin\.Click\b').Count
    $found = New-Object Collections.Generic.List[string]
    if ($n -ne 1) { $found.Add('L01 il tasto dell''accesso ha ' + [string]$n + ' collegamenti al codice invece di 1') }
    if ($text -notmatch '(?m)^\s*Protected Sub btnLogin_Click\(') { $found.Add('L02 gestore del tasto non trovato') }
    if ($text -notmatch '(?s)Sub btnLogin_Click.{0,200}?EnsureLoginPostOrigin\(\) Then Return\s+''[^\r\n]*\s+If HttpContext\.Current\.Items\(TemporaryPasswordItemKey\) IsNot Nothing Then Return') { $found.Add('L03 difesa della password provvisoria spostata o tolta') }
    if ($text -notmatch 'HttpContext\.Current\.Items\(LimitRequestItemKey\)') { $found.Add('L04 difesa del conteggio dei tentativi tolta') }
    return $found
}
$code = [IO.File]::ReadAllText((Join-Path $root 'login.aspx.vb'))
foreach ($x in (Read-Source $code)) { $bad.Add($x) }
if ($bad.Count -eq 0) {
    $sig = 'Protected Sub btnLogin_Click(ByVal sender As Object, ByVal e As System.EventArgs)'
    $mutants = @(
        @{ Id = 'M1_HANDLES_BACK'; Expect = 'L01'; Text = $code.Replace($sig, $sig + ' Handles btnLogin.Click') },
        @{ Id = 'M2_NO_TEMPORARY_GUARD'; Expect = 'L03'; Text = $code.Replace('If HttpContext.Current.Items(TemporaryPasswordItemKey) IsNot Nothing Then Return', '') },
        @{ Id = 'M3_NO_LIMIT_GUARD'; Expect = 'L04'; Text = $code.Replace('HttpContext.Current.Items(LimitRequestItemKey)', 'Nothing') }
    )
    foreach ($m in $mutants) {
        if ($m.Text -eq $code) { $bad.Add($m.Id + ' punto della mutazione non trovato'); continue }
        if (@((Read-Source $m.Text) | Where-Object { ([string]$_).StartsWith($m.Expect) }).Count -eq 0) { $bad.Add($m.Id + ' mutazione sopravvissuta') }
    }
}
if ($bad.Count -eq 0) { Write-Host 'LOGIN_SINGLE_RUN PASS (3 mutazioni viste)'; exit 0 }
foreach ($x in $bad) { Write-Host ('  FAIL ' + $x) }
Write-Host 'LOGIN_SINGLE_RUN FAIL'; exit 1
