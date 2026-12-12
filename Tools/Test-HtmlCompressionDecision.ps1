# SERVER-COMPRESSION-1B: gzip only for the HTML of an anonymous WebForms page (GET, 200, text/html, buffered, headers not sent,
# no Content-Encoding, gzip accepted, ViewState encrypted, switch on). Every other case must stay uncompressed.
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
Add-Type -AssemblyName System.Web
$src = [IO.File]::ReadAllText((Join-Path $Root 'App_Code/KeepStoreHtmlCompression.vb'))
$p = New-Object CodeDom.Compiler.CompilerParameters
$p.GenerateInMemory = $true
$p.CompilerOptions = '/optionInfer+ /optionExplicit+ /imports:Microsoft.VisualBasic'
@('System.dll', 'System.Core.dll', 'System.Web.dll', 'System.Configuration.dll') | ForEach-Object { [void]$p.ReferencedAssemblies.Add($_) }
$r = (New-Object Microsoft.VisualBasic.VBCodeProvider).CompileAssemblyFromSource($p, [string[]]@($src))
if ($r.Errors.HasErrors) { throw (($r.Errors | Where-Object { -not $_.IsWarning } | ForEach-Object { $_.ErrorText }) -join '; ') }
$T = $r.CompiledAssembly.GetType('KeepStoreHtmlCompression')
$fail = 0; $n = 0
function Check($name, $ok) { $script:n++; if ($ok) { "PASS $name" } else { $script:fail++; "FAIL $name" } }
$base = [ordered]@{ enabled = $true; isPage = $true; method = 'GET'; status = 200; type = 'text/html; charset=utf-8'; buffered = $true; written = $false; enc = $false; accept = 'gzip, deflate, br'; auth = $false; vs = $true }
function D($over) {
    $c = [ordered]@{}; foreach ($k in $base.Keys) { $c[$k] = $base[$k] }; foreach ($k in $over.Keys) { $c[$k] = $over[$k] }
    return $T::ShouldCompress($c.enabled, $c.isPage, $c.method, $c.status, $c.type, $c.buffered, $c.written, $c.enc, $c.accept, $c.auth, $c.vs)
}
Check 'pagina anonima GET 200 html: comprime' (D @{})
Check 'interruttore spento: no' (-not (D @{ enabled = $false }))
Check 'handler non pagina (.ashx): no' (-not (D @{ isPage = $false }))
Check 'HEAD: no' (-not (D @{ method = 'HEAD' }))
Check 'POST: no' (-not (D @{ method = 'POST' }))
Check 'get minuscolo: no' (-not (D @{ method = 'get' }))
foreach ($s in 301, 302, 304, 404, 410, 500) { Check "stato $s : no" (-not (D @{ status = $s })) }
Check 'json: no' (-not (D @{ type = 'application/json' }))
Check 'xml: no' (-not (D @{ type = 'text/xml' }))
Check 'tipo vuoto: no' (-not (D @{ type = '' }))
Check 'tipo nullo: no' (-not (D @{ type = $null }))
Check 'senza buffer: no' (-not (D @{ buffered = $false }))
Check 'intestazioni gia inviate: no' (-not (D @{ written = $true }))
Check 'Content-Encoding gia presente: no' (-not (D @{ enc = $true }))
Check 'utente collegato: no' (-not (D @{ auth = $true }))
Check 'ViewState non cifrato: no' (-not (D @{ vs = $false }))
Check 'senza Accept-Encoding: no' (-not (D @{ accept = '' }))
Check 'solo br: no' (-not (D @{ accept = 'br' }))
Check 'gzip;q=0: no' (-not (D @{ accept = 'gzip;q=0' }))
Check 'gzip; q=0.0: no' (-not (D @{ accept = 'deflate, gzip; q=0.0' }))
Check 'GZIP;q=0.5: si' (D @{ accept = 'br, GZIP;q=0.5' })
Check '*: si' (D @{ accept = '*' })
Check '*;q=0: no' (-not (D @{ accept = '*;q=0' }))
Check 'gzip;q=0 con *: no' (-not (D @{ accept = 'gzip;q=0, *' }))
Check 'x-gzip non basta: no' (-not (D @{ accept = 'x-gzip' }))
# signed-in detection from session values
$cases = @(
    @('LoginId', -1, $false), @('LoginId', 0, $false), @('LoginId', '', $false), @('LoginId', $null, $false), @('LoginId', '-1', $false),
    @('LoginId', 7, $true), @('LoginID', '12', $true), @('UtentiId', 51, $true), @('UtentiID', 'abc', $true), @('AuthenticatedAziendaID', 9, $true),
    @('LoginEmail', 'x@y.invalid', $true), @('LoginEmail', '  ', $false), @('LoginNomeCognome', 'Nome', $true), @('Login_User', 'u', $true))
foreach ($c in $cases) { Check ('collegato ' + $c[0] + '=' + [string]$c[1] + ' -> ' + $c[2]) ($T::IsAuthenticationValue($c[0], $c[1]) -eq $c[2]) }
Check 'tutte le chiavi di accesso controllate' ((@('LoginId', 'LoginID', 'LoginEmail', 'LoginNomeCognome', 'Login_User', 'UtentiId', 'UtentiID', 'AuthenticatedAziendaID') | Where-Object { $T::AuthenticationKeys -notcontains $_ }).Count -eq 0)
$g = [IO.File]::ReadAllText((Join-Path $Root 'Global.asax'))
Check 'Global.asax: ViewState cifrato prima della pagina' ($g -match 'Sub Application_PreRequestHandlerExecute[\s\S]{0,200}KeepStoreHtmlCompression\.ApplyViewStateEncryption\(Context\)')
Check 'Global.asax: compressione a pagina finita' ($g -match 'Sub Application_PostRequestHandlerExecute[\s\S]{0,200}KeepStoreHtmlCompression\.Apply\(Context\)')
"$n controlli, $fail falliti"
if ($fail) { exit 1 }
