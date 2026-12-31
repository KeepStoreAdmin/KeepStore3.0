[CmdletBinding()]
param()

# SITE-STALLED-PAYMENTS-1A. Lo script js/ks-payment-check.js chiede il controllo dei pagamenti fermi: poche pagine, al massimo ogni 5 minuti, mai un errore per il cliente.
# Esegue il file vero con un browser finto (node). Le regole del controllo si provano in Test-PayPalPayFirst.ps1 -PrivateMySql (T01-T27). Solo ASCII.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$node = Get-Command node -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
if (-not $node) {
    $package = @(Get-AppxPackage -Name 'OpenAI.Codex')
    if ($package.Count -gt 0) { $node = Join-Path $package[0].InstallLocation 'app\resources\cua_node\bin\node.exe' }
}
if (-not $node -or -not (Test-Path -LiteralPath $node)) { Write-Output 'NON ESEGUITO: node assente'; exit 1 }
$failed = 0
function Check([string]$name, [bool]$ok) { if ($ok) { Write-Output ('PASS ' + $name) } else { $script:failed++; Write-Output ('FAIL ' + $name) } }

$test = @'
const vm = require('vm'), fs = require('fs');
const code = fs.readFileSync(process.argv[2], 'utf8');
function run(path, o) {
  o = o || {}; const calls = [], events = {}, store = o.store || {};
  const storage = o.noStorage ? { getItem() { throw new Error('x'); }, setItem() { throw new Error('x'); } } : { getItem: k => k in store ? store[k] : null, setItem: (k, v) => { store[k] = v; } };
  const navigator = { webdriver: !!o.robot };
  if (!o.noBeacon) navigator.sendBeacon = function () { calls.push(Array.from(arguments)); return true; };
  const window = { location: { pathname: path }, localStorage: storage, addEventListener: (n, f) => { events[n] = f; } };
  vm.runInNewContext(code, { window, navigator, document: { currentScript: { getAttribute: () => '/controllo-pagamenti.ashx' }, readyState: 'loading' } });
  const early = calls.length; if (events.load) events.load();
  return { calls, early, store };
}
let bad = 0; const check = (n, ok) => { console.log((ok ? 'PASS ' : 'FAIL ') + n); if (!ok) bad++; };
const home = run('/');
check('J1 HOME: una chiamata, senza dati, dopo il caricamento', home.early === 0 && home.calls.length === 1 && home.calls[0].length === 1 && home.calls[0][0] === '/controllo-pagamenti.ashx');
check('J2 carrello, accesso, area cliente e ordini', ['/carrello.aspx', '/Login.aspx', '/myaccount.aspx', '/documenti.aspx', '/documentidettaglio.aspx'].every(p => run(p).calls.length === 1));
check('J3 mai dal catalogo, dal pagamento e dalle altre pagine', ['/articoli.aspx', '/articolo.aspx', '/ordine.aspx', '/BancaSella/responseClient.aspx', '/privacy.aspx'].every(p => run(p).calls.length === 0));
check('J4 ogni 5 minuti per browser', run('/', { store: home.store }).calls.length === 0 && run('/', { store: { ks_payment_check: String(Date.now() - 301000) } }).calls.length === 1);
check('J5 robot dichiarati esclusi', run('/', { robot: true }).calls.length === 0);
check('J6 memoria o invio non disponibili: nessun errore', run('/', { noStorage: true }).calls.length === 1 && run('/', { noBeacon: true }).calls.length === 0);
process.exit(bad ? 1 : 0);
'@
$file = Join-Path ([IO.Path]::GetTempPath()) ('ks-payment-check-' + [Guid]::NewGuid().ToString('N') + '.js')
try {
    [IO.File]::WriteAllText($file, $test)
    & $node $file (Join-Path $root 'Public\assets\keepstore\js\ks-payment-check.js') | ForEach-Object { Write-Output $_ }
    if ($LASTEXITCODE -ne 0) { $failed++ }
} finally { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }

$master = [IO.File]::ReadAllText((Join-Path $root 'Page.master'))
Check 'P1 la pagina comune carica lo script una volta, senza rallentare' (([regex]::Matches($master, 'ks-payment-check\.js')).Count -eq 1 -and $master -match 'ks-payment-check\.js"\) %>\?v=[^"]+" data-endpoint="<%= ResolveUrl\("~/controllo-pagamenti\.ashx"\) %>" defer></script>')
Check 'P2 indirizzo collegato alla classe' ([IO.File]::ReadAllText((Join-Path $root 'controllo-pagamenti.ashx')) -match 'Class="KeepStoreStalledPaymentsHandler"')
$code = [IO.File]::ReadAllText((Join-Path $root 'App_Code\KeepStoreStalledPayments.vb'))
$order = @('QueryString.Count <> 0 OrElse Not IsHttps', 'NativeSmtpAllowed() Then Return', 'StorefrontSeoTenantContext.Resolve(context)', 'TryEnter(tenant.CompanyId', 'KeepStoreStalledPayments.RunLocked(connectionString') | ForEach-Object { $code.IndexOf($_) }
Check 'P3 controlli prima di aprire il database, in ordine' (($order -notcontains -1) -and (($order -join ',') -eq (($order | Sort-Object) -join ',')))
Write-Output ('RESULT=' + $(if ($failed -eq 0) { 'PASS' } else { 'FAIL' }))
exit $(if ($failed -eq 0) { 0 } else { 1 })
