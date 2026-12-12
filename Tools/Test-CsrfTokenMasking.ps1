# SERVER-COMPRESSION-1B: the session anti-forgery token must never appear twice with the same bytes (BREACH).
# Compiles App_Code/CatalogAsyncCartSupport.vb with a real in-memory session and checks: every emission differs,
# every emission validates, the raw session secret is refused, tampered/short/empty values are refused,
# a token of another session is refused, no session = empty token and refusal.
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
Add-Type -AssemblyName System.Web
$src = [IO.File]::ReadAllText((Join-Path $Root 'App_Code/CatalogAsyncCartSupport.vb'))
$runner = @'
Imports System
Imports System.Web
Imports System.Web.SessionState
Public Class CsrfRunner
    Public Shared Function NewContext() As HttpContext
        Dim ctx As New HttpContext(New HttpRequest("x.aspx", "https://shop.invalid/x.aspx", ""), New HttpResponse(New IO.StringWriter()))
        Dim container As New HttpSessionStateContainer(Guid.NewGuid().ToString("N"), New SessionStateItemCollection(), New HttpStaticObjectsCollection(), 20, True, HttpCookieMode.UseCookies, SessionStateMode.InProc, False)
        SessionStateUtility.AddHttpSessionStateToContext(ctx, container)
        Return ctx
    End Function
    Public Shared Function Emit(ByVal ctx As HttpContext) As String
        Return CatalogAsyncCartSupport.GetOrCreateCsrfToken(ctx)
    End Function
    Public Shared Function Valid(ByVal ctx As HttpContext, ByVal t As String) As Boolean
        Return CatalogAsyncCartSupport.ValidateCsrfToken(ctx, t)
    End Function
    Public Shared Function Secret(ByVal ctx As HttpContext) As String
        Return Convert.ToString(ctx.Session("KeepStore:CatalogAsyncCart:Csrf"))
    End Function
    Public Shared Function NoSession() As HttpContext
        Return New HttpContext(New HttpRequest("x.aspx", "https://shop.invalid/x.aspx", ""), New HttpResponse(New IO.StringWriter()))
    End Function
End Class
'@
$p = New-Object CodeDom.Compiler.CompilerParameters
$p.GenerateInMemory = $true
$p.CompilerOptions = '/optionInfer+ /optionExplicit+ /optionStrict- /imports:Microsoft.VisualBasic'
@('System.dll', 'System.Core.dll', 'System.Web.dll') | ForEach-Object { [void]$p.ReferencedAssemblies.Add($_) }
$r = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($src, $runner))
if ($r.Errors.HasErrors) { throw (($r.Errors | Where-Object { -not $_.IsWarning } | ForEach-Object { $_.ErrorText }) -join '; ') }
$R = $r.CompiledAssembly.GetType('CsrfRunner')
$fail = 0; $n = 0
function Check($name, $ok) { $script:n++; if ($ok) { "PASS $name" } else { $script:fail++; "FAIL $name" } }

$a = $R::NewContext(); $b = $R::NewContext()
$t = @(); for ($i = 0; $i -lt 20; $i++) { $t += $R::Emit($a) }
Check 'ogni emissione e diversa' ((@($t | Sort-Object -Unique)).Count -eq 20)
Check 'ogni emissione e valida' (@($t | Where-Object { -not $R::Valid($a, $_) }).Count -eq 0)
$secret = $R::Secret($a)
Check 'il segreto esiste in sessione' ($secret.Length -gt 0)
Check 'il segreto non compare in nessuna emissione' (@($t | Where-Object { $_.Contains($secret) }).Count -eq 0)
Check 'il segreto grezzo e rifiutato' (-not $R::Valid($a, $secret))
Check 'le emissioni hanno la stessa lunghezza' ((@($t | ForEach-Object { $_.Length } | Sort-Object -Unique)).Count -eq 1)
Check 'il segreto resta lo stesso fra le emissioni' ($R::Secret($a) -eq $secret)
$x = $t[0]; $c = if ($x[5] -eq 'A') { 'B' } else { 'A' }
Check 'gettone alterato rifiutato' (-not $R::Valid($a, $x.Substring(0, 5) + $c + $x.Substring(6)))
Check 'gettone troncato rifiutato' (-not $R::Valid($a, $x.Substring(0, $x.Length - 4)))
Check 'gettone vuoto rifiutato' (-not $R::Valid($a, ''))
Check 'gettone nullo rifiutato' (-not $R::Valid($a, $null))
Check 'gettone non base64 rifiutato' (-not $R::Valid($a, ('!' * $x.Length)))
[void]$R::Emit($b)
Check 'gettone di un''altra sessione rifiutato' (-not $R::Valid($b, $x))
$ns = $R::NoSession()
Check 'senza sessione: gettone vuoto' ([string]::IsNullOrEmpty($R::Emit($ns)))
Check 'senza sessione: rifiutato' (-not $R::Valid($ns, $x))
Check 'due campi uniti da una virgola rifiutati' (-not $R::Valid($a, $t[0] + ',' + $t[1]))
Check 'gettone troppo lungo rifiutato' (-not $R::Valid($a, $x + ('A' * 5000)))
Check 'gettone con un carattere in piu rifiutato' (-not $R::Valid($a, $x + 'A'))
Check 'gettone senza caratteri da codificare in un attributo o un modulo' (@($t | Where-Object { $_ -notmatch '^[A-Za-z0-9_-]+$' }).Count -eq 0)
"$n controlli, $fail falliti"
if ($fail) { exit 1 }
