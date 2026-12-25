[CmdletBinding()]
param([switch]$SkipBrowser, [switch]$SkipMutants)

# SITE-TENANT-ACCENT-PER-SITE-1A. Il colore del negozio sta in appSettings.config (solo sul server), non nel foglio che si pubblica:
#   KeepStore.Theme.AccentColor               colore del negozio
#   KeepStore.Theme.AccentColor.<id azienda>  colore di una sola azienda, prevale (siti con piu aziende)
# SITE-CONTROL-PANEL-1A: sopra tutti vale il colore scelto dal gestionale (qui un doppione; la lettura vera e in Test-PannelloSito.ps1).
# (a) classe vera compilata con vbc, valori letti da un vero appSettings.config; (b) le due pagine scrivono il tag DOPO il foglio;
# (c) browser senza sito: i fogli veri nell'ordine vero delle pagine, piu il tag vero, e si leggono i colori calcolati.
# Non usa il sito LAB. Solo ASCII (Windows PowerShell 5.1).

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$paths = @{ Class = 'App_Code\KeepStoreTenantAccent.vb'; Master = 'Page.master'; Vetrina = 'vetrina_interna.aspx'; Example = 'appSettings.config.example' }
$source = @{}
foreach ($k in $paths.Keys) { $p = Join-Path $root $paths[$k]; $source[$k] = $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '' }) }
$cssDir = Join-Path $root 'Public\assets\keepstore\css'
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-accent-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $work)
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$token = '<%= KeepStoreTenantAccent.StyleTag(Context) %>'
$violet = '<style>body[data-ks-company="1"]{--ks-accent:#6B3A5E}</style>'

# nome | chiavi (nome=valore) | azienda | atteso
$cases = @(
    @{ N = 'nessuna chiave'; K = @{}; C = 1; E = '' },
    @{ N = 'chiave vuota'; K = @{ '' = '' }; C = 1; E = '' },
    @{ N = 'colore del negozio'; K = @{ '' = '#6B3A5E' }; C = 1; E = $violet },
    @{ N = 'minuscolo con spazi ai lati'; K = @{ '' = ' #6b3a5e ' }; C = 1; E = $violet },
    @{ N = 'tre cifre'; K = @{ '' = '#63E' }; C = 1; E = '' },
    @{ N = 'otto cifre'; K = @{ '' = '#6B3A5EFF' }; C = 1; E = '' },
    @{ N = 'nome di un colore'; K = @{ '' = 'purple' }; C = 1; E = '' },
    @{ N = 'chiusura del tag'; K = @{ '' = '#6B3A5E}</style><b>' }; C = 1; E = '' },
    @{ N = 'a capo in coda'; K = @{ '' = "#6B3A5E`n;x" }; C = 1; E = '' },
    @{ N = 'cifre non ASCII'; K = @{ '' = ('#' + ([string][char]0x0661) * 6) }; C = 1; E = '' },
    @{ N = 'azienda che prevale'; K = @{ '' = '#6B3A5E'; '.2' = '#8C6A2E' }; C = 2; E = '<style>body[data-ks-company="2"]{--ks-accent:#8C6A2E}</style>' },
    @{ N = 'chiave di un''altra azienda'; K = @{ '.2' = '#8C6A2E' }; C = 1; E = '' },
    @{ N = 'chiave d''azienda sbagliata: vale il negozio'; K = @{ '' = '#6B3A5E'; '.1' = 'viola' }; C = 1; E = $violet },
    @{ N = 'chiave d''azienda vuota: vale il negozio'; K = @{ '' = '#6B3A5E'; '.1' = '' }; C = 1; E = $violet },
    @{ N = 'un''altra azienda dello stesso sito'; K = @{ '' = '#6B3A5E'; '.2' = '#8C6A2E' }; C = 3; E = '<style>body[data-ks-company="3"]{--ks-accent:#6B3A5E}</style>' },
    @{ N = 'azienda risolta per host'; K = @{ '' = '#6B3A5E' }; C = 'host1'; E = $violet },
    @{ N = 'host sconosciuto'; K = @{ '' = '#6B3A5E' }; C = 'ignoto'; E = '' },
    @{ N = 'errore nella risoluzione'; K = @{ '' = '#6B3A5E' }; C = 'errore'; E = '' },
    @{ N = 'azienda ignota'; K = @{ '' = '#6B3A5E' }; C = 0; E = '' },
    @{ N = 'azienda negativa'; K = @{ '' = '#6B3A5E' }; C = -1; E = '' },
    @{ N = 'gestionale senza altre voci'; K = @{}; C = 1; D = '#1F5FA8'; E = '<style>body[data-ks-company="1"]{--ks-accent:#1F5FA8}</style>' },
    @{ N = 'gestionale prevale su azienda e negozio'; K = @{ '' = '#6B3A5E'; '.1' = '#8C6A2E' }; C = 'host1'; D = '#1f5fa8'; E = '<style>body[data-ks-company="1"]{--ks-accent:#1F5FA8}</style>' },
    @{ N = 'gestionale non valido: vale il server'; K = @{ '' = '#6B3A5E' }; C = 1; D = '#1F5FA8}</style><b>'; E = $violet },
    @{ N = 'gestionale di un''altra azienda: vale il server'; K = @{ '' = '#8C6A2E' }; C = 2; D = '#1F5FA8'; E = '<style>body[data-ks-company="2"]{--ks-accent:#8C6A2E}</style>' }
)
$harness = @'
Imports System
Module Harness
    Function Main(args As String()) As Integer
        KeepStoreSiteSettings.Color = args(1)
        Dim id As Integer
        If Integer.TryParse(args(0), id) Then
            Console.Write("[" & KeepStoreTenantAccent.StyleTag(id) & "]")
        Else
            StorefrontSeoTenantContext.Mode = args(0)
            Console.Write("[" & KeepStoreTenantAccent.StyleTag(DirectCast(Nothing, System.Web.HttpContext)) & "]")
        End If
        Return 0
    End Function
End Module
' Doppione del colore scelto dal gestionale: vale per l'azienda 1.
Public Class KeepStoreSiteSettings
    Public Shared Color As String
    Public Shared Function AccentColorForCompany(companyId As Integer) As String
        Return If(companyId = 1, Color, "")
    End Function
End Class
' Doppione della sola risoluzione dell'azienda (quella vera legge il database).
Public Class StorefrontSeoTenantIdentity
    Public CompanyId As Integer = 1
End Class
Public Class StorefrontSeoTenantContext
    Public Shared Mode As String
    Public Shared Function Resolve(context As System.Web.HttpContext) As StorefrontSeoTenantIdentity
        If Mode = "errore" Then Throw New InvalidOperationException()
        If Mode = "ignoto" Then Return Nothing
        Return New StorefrontSeoTenantIdentity()
    End Function
End Class
'@

function Test-Class([string]$classText, [string]$name) {
    # Restituisce i casi sbagliati. Ogni caso: exe vero con il suo appSettings in un file a parte (configSource), come sui server.
    $bad = New-Object 'System.Collections.Generic.List[string]'
    if ($classText -eq '') { $bad.Add('la classe non esiste'); return , $bad }
    $dir = Join-Path $work $name
    [void](New-Item -ItemType Directory -Path $dir)
    [IO.File]::WriteAllText((Join-Path $dir 'c.vb'), $classText)
    [IO.File]::WriteAllText((Join-Path $dir 'h.vb'), $harness)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /optionstrict+ /target:exe /r:System.Configuration.dll /r:System.Web.dll "/out:$exe" (Join-Path $dir 'c.vb') (Join-Path $dir 'h.vb')
    if ($LASTEXITCODE -ne 0) { $bad.Add('non compila: ' + (($out | Select-Object -Last 3) -join ' ')); return , $bad }
    [IO.File]::WriteAllText($exe + '.config', '<?xml version="1.0"?><configuration><appSettings configSource="appSettings.config" /></configuration>')
    foreach ($case in $cases) {
        $xml = '<?xml version="1.0" encoding="utf-8"?><appSettings>'
        foreach ($k in $case.K.Keys) { $xml += '<add key="KeepStore.Theme.AccentColor' + $k + '" value="' + [Security.SecurityElement]::Escape($case.K[$k]).Replace("`n", '&#10;') + '" />' }
        [IO.File]::WriteAllText((Join-Path $dir 'appSettings.config'), $xml + '</appSettings>')
        $got = [string](& $exe ([string]$case.C) $(if ($case.ContainsKey('D')) { $case.D } else { '-' }))
        if ($LASTEXITCODE -ne 0 -or $got -cne ('[' + $case.E + ']')) { $bad.Add($case.N + ': ' + $got) }
    }
    return , $bad
}

function Test-Wiring($t) {
    $bad = New-Object 'System.Collections.Generic.List[string]'
    foreach ($page in @('Master', 'Vetrina')) {
        $sheet = $t[$page].IndexOf('css/tenant-accent.css', [StringComparison]::Ordinal); $tag = $t[$page].IndexOf($token, [StringComparison]::Ordinal); $head = $t[$page].IndexOf('</head>', [StringComparison]::Ordinal)
        if ($sheet -lt 0 -or $tag -lt $sheet -or $tag -gt $head -or $t[$page].IndexOf($token, $tag + 1, [StringComparison]::Ordinal) -ge 0) { $bad.Add($page + ': il tag sta una volta sola, nella testata, dopo tenant-accent.css') }
    }
    if ($t.Example -notmatch '<add key="KeepStore\.Theme\.AccentColor" value="" />') { $bad.Add('appSettings.config.example: chiave vuota') }
    return , $bad
}

function Get-Frame([string]$pageText, [string]$tag, [string]$company) {
    # I fogli del tema nell'ordine in cui la pagina li richiama, con il tag al posto del suo segnaposto.
    $html = '<!doctype html><html><head>'
    foreach ($m in [regex]::Matches($pageText, 'ThemeManager\.Asset\("css/([a-z\-\.]+\.css)"\)|<%= KeepStoreTenantAccent\.StyleTag\(Context\) %>')) {
        if ($m.Groups[1].Success) { $f = Join-Path $cssDir $m.Groups[1].Value; if (Test-Path -LiteralPath $f) { $html += '<style>' + [IO.File]::ReadAllText($f) + '</style>' } } else { $html += $tag }
    }
    return $html + '</head><body data-ks-company="' + $company + '"><button class="ks-guide-primary">x</button><span class="new-price">1</span></body></html>'
}

$fails = New-Object 'System.Collections.Generic.List[string]'
$browser = $null
try {
    foreach ($b in (Test-Class $source.Class 'base')) { $fails.Add('classe: ' + $b) }
    if ($fails.Count -eq 0) { Write-Host ('  ok   classe: ' + $cases.Count + ' casi letti da un vero appSettings.config') }
    $wiring = Test-Wiring $source
    foreach ($b in $wiring) { $fails.Add('pagine: ' + $b) }
    if ($wiring.Count -eq 0) { Write-Host '  ok   pagine: tag dopo il foglio, stessa azienda, modello con la chiave' }

    if (-not $SkipBrowser) {
        . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
        $early = $source.Master.Replace($token, '').Replace('<link rel="stylesheet" href="<%= ThemeManager.Asset("css/tenant-accent.css")', $token + '<link rel="stylesheet" href="<%= ThemeManager.Asset("css/tenant-accent.css")')
        $frames = @(
            @{ N = 'master senza chiave, azienda 1'; H = (Get-Frame $source.Master '' '1'); E = '#D80027' },
            @{ N = 'master senza chiave, azienda 2'; H = (Get-Frame $source.Master '' '2'); E = '#FF8C00' },
            @{ N = 'master con chiave'; H = (Get-Frame $source.Master $violet '1'); E = '#6B3A5E' },
            @{ N = 'vetrina con chiave'; H = (Get-Frame $source.Vetrina $violet '1'); E = '#6B3A5E' },
            @{ N = 'vetrina senza chiave'; H = (Get-Frame $source.Vetrina '' '1'); E = '#D80027' },
            @{ N = 'mutazione: tag prima del foglio'; H = (Get-Frame $early $violet '1'); E = '#D80027' }
        )
        $page = '<!doctype html><meta charset="utf-8"><body><script>var F=' + (ConvertTo-Json @($frames | ForEach-Object { $_.H }) -Compress).Replace('</', '<\/') + ';</script></body>'
        $file = Join-Path $work 'p.html'
        [IO.File]::WriteAllText($file, $page, (New-Object Text.UTF8Encoding($false)))
        $browser = Start-KsBrowser -LoopbackHosts @('localhost') -Width 1000 -Height 800
        Open-KsUrl $browser ('file:///' + $file.Replace('\', '/'))
        $js = '(async function(){var out=[];for(var i=0;i<F.length;i++){var f=document.createElement("iframe");await new Promise(function(r){f.onload=r;f.srcdoc=F[i];document.body.appendChild(f);});var d=f.contentDocument,w=f.contentWindow,b=w.getComputedStyle(d.body);' +
            'var p=d.createElement("i");d.body.appendChild(p);function c(v){p.style.color="";p.style.color=v;return w.getComputedStyle(p).color;}' +
            'out.push({a:b.getPropertyValue("--ks-accent").trim().toUpperCase(),primary:c("var(--primary)"),want:c(b.getPropertyValue("--ks-accent")),hover:c("var(--ks-accent-hover)"),price:c("var(--ks-price-accent)"),btn:w.getComputedStyle(d.querySelector(".ks-guide-primary")).backgroundColor});f.remove();}return JSON.stringify(out);})()'
        $seen = @((Invoke-KsJs $browser $js) | ConvertFrom-Json | ForEach-Object { $_ })
        if ($seen.Count -ne $frames.Count) { $fails.Add('browser: ' + $seen.Count + ' pagine su ' + $frames.Count) }
        for ($i = 0; $i -lt [Math]::Min($seen.Count, $frames.Count); $i++) {
            $s = $seen[$i]
            if ($s.a -ceq $frames[$i].E -and $s.primary -eq $s.want -and $s.price -eq 'rgb(216, 0, 39)') { Write-Host ('  ok   browser: ' + $frames[$i].N + ' -> ' + $s.a) }
            else { $fails.Add('browser: ' + $frames[$i].N + ' -> ' + (ConvertTo-Json $s -Compress)) }
        }
        if ($seen.Count -ge 3 -and $seen[2].hover -eq $seen[0].hover) { $fails.Add('browser: il colore dell''hover non segue il colore del negozio') }
    }

    if (-not $SkipMutants -and $fails.Count -eq 0) {
        $mutants = @(
            @{ N = 'validazione senza fine riga'; O = '\z'; W = '' },
            @{ N = 'cifre non limitate'; O = '{6}'; W = '{3,8}' },
            @{ N = 'chiave dell''azienda ignorata'; O = 'SettingName & "."'; W = 'SettingName & ".off."' },
            @{ N = 'colore del gestionale ignorato'; O = 'Normalize(KeepStoreSiteSettings.AccentColorForCompany(companyId))'; W = '""' },
            @{ N = 'il server prevale sul gestionale'; O = 'If color.Length = 0 Then color = ReadColor(SettingName & "." & id)'; W = 'If ReadColor(SettingName & "." & id).Length > 0 Then color = ReadColor(SettingName & "." & id)' },
            @{ N = 'azienda ignota accettata'; O = 'companyId <= 0'; W = 'companyId < -5' }
        )
        $n = 0
        foreach ($m in $mutants) {
            $n++
            if ($source.Class.IndexOf($m.O, [StringComparison]::Ordinal) -lt 0) { $fails.Add('mutazione non applicabile: ' + $m.N); continue }
            $r = Test-Class ($source.Class.Replace($m.O, $m.W)) ('m' + $n)
            if ($r.Count -gt 0 -and $r[0] -notlike 'non compila*') { Write-Host ('  ok   mutazione presa: ' + $m.N + ' (' + $r[0].Split(':')[0] + ')') } else { $fails.Add('mutazione sopravvissuta: ' + $m.N + ' ' + ($r -join ' ')) }
        }
        foreach ($k in @('Master', 'Vetrina')) {
            foreach ($where in @('tolto', 'prima del foglio')) {
                $copy = $source.Clone(); $copy[$k] = $copy[$k].Replace($token, '')
                if ($where -ne 'tolto') { $copy[$k] = $copy[$k].Replace('</title>', '</title>' + $token).Replace('<head runat="server">', '<head runat="server">' + $token) }
                if ((Test-Wiring $copy).Count -gt 0) { Write-Host ('  ok   mutazione presa: richiamo ' + $where + ' in ' + $paths[$k]) } else { $fails.Add('mutazione sopravvissuta: richiamo ' + $where + ' in ' + $k) }
            }
        }
    }
} finally {
    if ($browser) { Stop-KsBrowser $browser }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
foreach ($f in $fails) { Write-Host ('  FAIL ' + $f) }
if ($fails.Count -gt 0) { Write-Host ('TENANT_ACCENT_PER_SITE FAIL (' + $fails.Count + ')'); exit 1 }
Write-Host 'TENANT_ACCENT_PER_SITE PASS'
exit 0
