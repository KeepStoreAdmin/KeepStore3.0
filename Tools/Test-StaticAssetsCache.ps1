# SITE-STATIC-ASSETS-CACHE-1A - cache del browser per i file del tema (7 giorni) e per le immagini (1 giorno).
# (S) sorgente: ogni CSS/JS del tema richiamato dalle pagine ha ?v=; i due web.config di cartella contengono solo clientCache
#     con la durata decisa; Sync e Guardia del LAB includono esattamente quei due web.config e nessun altro.
# (M) mutazioni sul sorgente in memoria: ogni difetto noto deve far fallire (S).
# (L) LAB (-Lab): pagine con il contenuto atteso, ogni CSS/JS versionato, intestazioni Cache-Control attese.
# Uso: powershell -NoProfile -ExecutionPolicy RemoteSigned -File Tools\Test-StaticAssetsCache.ps1 [-Lab]
# Solo ASCII. Nessun segreto, nessuna scrittura.
[CmdletBinding()]
param([switch]$Lab, [string]$LabHost = 'www.taikun.it', [int]$LabPort = 18843)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = Split-Path -Parent $PSScriptRoot
$fails = New-Object System.Collections.Generic.List[string]
$ThemeAge = '7.00:00:00'; $ImageAge = '1.00:00:00'
$ThemeCfg = 'Public/assets/keepstore/web.config'; $ImageCfg = 'Public/assets/images/web.config'

function Read-Text([string]$rel) {
    $p = Join-Path $root $rel.Replace('/', '\')
    if (-not [IO.File]::Exists($p)) { return $null }
    return [IO.File]::ReadAllText($p)
}

$pages = @{}
Get-ChildItem -Path $root -Recurse -File -Include *.master, *.aspx, *.ascx | Where-Object { $_.FullName -notmatch '\\(Tools|tests|\.claude|\.git|obj|bin)\\' } | ForEach-Object {
    $pages[$_.FullName.Substring($root.Length + 1)] = [IO.File]::ReadAllText($_.FullName)
}
$src = @{
    pages = $pages
    theme = Read-Text $ThemeCfg
    image = Read-Text $ImageCfg
    sync = Read-Text 'Tools/Sync-KeepStoreLabSite.ps1'
    guard = Read-Text 'Tools/KeepStoreLabSiteGuard.ps1'
}

function Test-CacheConfig([string]$text, [string]$age, [string]$name) {
    $out = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrEmpty($text)) { $out.Add($name + ' assente'); return $out }
    try { $x = [xml]$text } catch { $out.Add($name + ' non e XML valido'); return $out }
    $all = @($x.SelectNodes('//*'))
    $names = @($all | ForEach-Object { $_.LocalName })
    $expected = @('configuration', 'system.webServer', 'staticContent', 'clientCache')
    if (($names -join '/') -cne ($expected -join '/')) { $out.Add($name + ' contiene elementi diversi da staticContent/clientCache: ' + ($names -join '/')) }
    $cc = $x.SelectSingleNode('/configuration/system.webServer/staticContent/clientCache')
    if ($null -eq $cc) { $out.Add($name + ' senza clientCache'); return $out }
    if ($cc.GetAttribute('cacheControlMode') -cne 'UseMaxAge') { $out.Add($name + ' cacheControlMode diverso da UseMaxAge') }
    if ($cc.GetAttribute('cacheControlMaxAge') -cne $age) { $out.Add($name + ' durata ' + $cc.GetAttribute('cacheControlMaxAge') + ' invece di ' + $age) }
    if (@($cc.Attributes).Count -ne 2) { $out.Add($name + ' clientCache con attributi in piu') }
    return $out
}

function Get-SourceFailures($s) {
    $out = New-Object System.Collections.Generic.List[string]
    $refRx = [regex]'ThemeManager\.Asset\("((?:css|js|fonts|icons)/[^"]+\.(?:css|js))"\)(.{0,16})'
    $count = 0
    foreach ($k in $s.pages.Keys) {
        foreach ($m in $refRx.Matches($s.pages[$k])) {
            $count++
            if ($m.Groups[2].Value -notmatch '^\s*(?:%>|&\s*")\?v=[A-Za-z0-9\-]+') { $out.Add('S01 senza versione: ' + $k + ' ' + $m.Groups[1].Value) }
        }
    }
    if ($count -lt 80) { $out.Add('S02 riferimenti trovati ' + $count + ' (attesi almeno 80)') }
    foreach ($f in (Test-CacheConfig $s.theme $ThemeAge $ThemeCfg)) { $out.Add('S03 ' + $f) }
    foreach ($f in (Test-CacheConfig $s.image $ImageAge $ImageCfg)) { $out.Add('S04 ' + $f) }
    $list = "@('public/assets/keepstore/web.config', 'public/assets/images/web.config')"
    if (-not $s.sync.Contains('$script:IncludedSiteConfigs = ' + $list)) { $out.Add('S05 Sync: elenco dei web.config di cartella diverso') }
    if (-not $s.sync.Contains('if ($script:IncludedSiteConfigs -contains $low) { return $true }')) { $out.Add('S06 Sync: elenco non usato') }
    if (-not $s.sync.Contains("if (`$leaf.StartsWith('web.config')) { return `$false }")) { $out.Add('S07 Sync: filtro dei web.config tolto') }
    if (-not $s.guard.Contains('$script:LabGuardIncludedConfigs = ' + $list)) { $out.Add('S08 Guardia: elenco dei web.config di cartella diverso') }
    if (-not $s.guard.Contains('if ($script:LabGuardIncludedConfigs -contains $low) { return $true }')) { $out.Add('S09 Guardia: elenco non usato') }
    if (-not $s.guard.Contains("`$leaf.StartsWith('web.config') -or")) { $out.Add('S10 Guardia: filtro dei web.config tolto') }
    return $out
}

foreach ($f in (Get-SourceFailures $src)) { $fails.Add($f) }

# ---- mutazioni: ognuna deve far fallire (S) ----
function Copy-Src($s) {
    $p = @{}; foreach ($k in $s.pages.Keys) { $p[$k] = $s.pages[$k] }
    return @{ pages = $p; theme = $s.theme; image = $s.image; sync = $s.sync; guard = $s.guard }
}
$mutants = [ordered]@{
    'M01 token tolto da bootstrap' = { param($c) $k = 'Page.master'; $c.pages[$k] = $c.pages[$k].Replace('css/bootstrap.min.css") %>?v=20261217-static-cache-1a', 'css/bootstrap.min.css") %>'); $c }
    'M02 durata 365 giorni' = { param($c) $c.theme = $c.theme.Replace('7.00:00:00', '365.00:00:00'); $c }
    'M03 mimeMap aggiunto' = { param($c) $c.image = $c.image.Replace('</staticContent>', '<mimeMap fileExtension=".webp" mimeType="image/webp" /></staticContent>'); $c }
    'M04 percorso diverso in Sync' = { param($c) $c.sync = $c.sync.Replace("'public/assets/images/web.config')", "'public/assets/web.config')"); $c }
    'M05 web.config del sito in Guardia' = { param($c) $c.guard = $c.guard.Replace("'public/assets/images/web.config')", "'public/assets/images/web.config', 'web.config')"); $c }
    'M06 token tolto da product-ui.js' = { param($c) $k = 'articolo.aspx'; $c.pages[$k] = $c.pages[$k].Replace('js/product-ui.js") %>?v=20261217-static-cache-1a', 'js/product-ui.js") %>'); $c }
    'M07 filtro web.config tolto da Sync' = { param($c) $c.sync = $c.sync.Replace("if (`$leaf.StartsWith('web.config')) { return `$false }", "if (`$false) { return `$false }"); $c }
}
foreach ($name in $mutants.Keys) {
    $c = Copy-Src $src
    $before = $c.theme + $c.image + $c.sync + $c.guard + ($c.pages.Values -join '')
    try { $c = & $mutants[$name] $c } catch { $fails.Add($name + ': mutazione non applicabile (' + $_.Exception.Message + ')'); continue }
    $after = $c.theme + $c.image + $c.sync + $c.guard + ($c.pages.Values -join '')
    if ($before -ceq $after) { $fails.Add($name + ': mutazione non applicata (testo cercato assente)'); continue }
    if (@(Get-SourceFailures $c).Count -eq 0) { $fails.Add($name + ': mutazione NON rilevata') }
}

# ---- LAB ----
if ($Lab) {
    $base = 'https://' + $LabHost + ':' + $LabPort
    $resolve = $LabHost + ':' + $LabPort + ':127.0.0.1'
    function Get-Lab([string]$path) {
        $tmp = [IO.Path]::GetTempFileName()
        try {
            $hdr = & curl.exe -sk --compressed --max-time 60 --resolve $resolve -D - -o $tmp ($base + $path)
            return @{ head = ($hdr -join "`n"); body = [IO.File]::ReadAllText($tmp) }
        } finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
    }
    function Get-Header($r, [string]$name) {
        $m = [regex]::Matches($r.head, '(?im)^' + [regex]::Escape($name) + ':\s*(.+?)\s*$')
        if ($m.Count -eq 0) { return '' }
        return $m[$m.Count - 1].Groups[1].Value
    }
    $checks = @(
        @{ p = '/Default.aspx'; mark = 'id="ksHomeHero"|ks-home'; id = 'L01 HOME' },
        @{ p = '/articoli.aspx?st=1'; mark = 'ksCatalogPage'; id = 'L02 catalogo' },
        @{ p = '/articolo.aspx?id=18703'; mark = 'product-ui.js'; id = 'L03 scheda prodotto' },
        @{ p = '/carrello.aspx'; mark = 'bootstrap\.min\.css\?v=20261217-static-cache-1a'; id = 'L04 carrello' }
    )
    $assets = New-Object System.Collections.Generic.HashSet[string]
    foreach ($ck in $checks) {
        $r = Get-Lab $ck.p
        if ($r.head -notmatch 'HTTP/\S+ 200') { $fails.Add($ck.id + ' non risponde 200'); continue }
        if ($r.body -notmatch $ck.mark) { $fails.Add($ck.id + ' senza il contenuto atteso (' + $ck.mark + ')') }
        if ((Get-Header $r 'Cache-Control') -match 'max-age=(604800|86400)') { $fails.Add($ck.id + ' la pagina ha preso la cache dei file statici') }
        foreach ($m in [regex]::Matches($r.body, '(?:href|src)="(/Public/assets/keepstore/(?:css|js)/[^"]+)"')) {
            $u = $m.Groups[1].Value
            if ($u -notmatch '\?v=[A-Za-z0-9\-]+') { $fails.Add($ck.id + ' file del tema senza versione: ' + $u) }
            [void]$assets.Add($u)
        }
    }
    if ($assets.Count -lt 44) { $fails.Add('L05 file del tema trovati ' + $assets.Count + ' (attesi almeno 44)') }
    foreach ($u in @('/Public/assets/keepstore/css/bootstrap.min.css?v=20261217-static-cache-1a', '/Public/assets/keepstore/js/jquery.min.js?v=20261217-static-cache-1a')) {
        $r = Get-Lab $u
        $cc = Get-Header $r 'Cache-Control'
        if ($r.head -notmatch 'HTTP/\S+ 200' -or $cc -notmatch '^max-age=604800$') { $fails.Add('L06 ' + $u + ' Cache-Control=' + $cc) }
    }
    $img = Get-Lab '/Public/assets/images/img/placeholder.svg'
    $cc = Get-Header $img 'Cache-Control'
    if ($img.head -notmatch 'HTTP/\S+ 200' -or $cc -notmatch '^max-age=86400$') { $fails.Add('L07 immagine Cache-Control=' + $cc) }
}

if ($fails.Count -gt 0) { $fails | ForEach-Object { Write-Output ('FAIL ' + $_) }; Write-Output ('STATIC_ASSETS_CACHE_FAIL ' + $fails.Count); exit 1 }
Write-Output ('STATIC_ASSETS_CACHE_PASS mutazioni=' + $mutants.Count + $(if ($Lab) { ' lab=si' } else { ' lab=no' }))
exit 0
