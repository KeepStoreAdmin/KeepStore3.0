[CmdletBinding()]
param(
    # Prova sul sito del LAB (lettura anonima, nessuna scrittura).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    [string]$LabSite = 'C:\Temp\KeepStoreRegOrderLab-20261025\site',
    # Fotografia del menu desktop della stable (link, testo, percorso corrente) per il confronto dopo l'inserimento.
    [string]$BaselineFile
)

# SITE-PERF-2B - menu Catalogo del computer in due parti (05/12/2026). La pagina scrive solo le voci dei settori; i pannelli
# (categorie e tipologie) arrivano una volta da catalog-menu.ashx: risposta senza sessione, pubblica e memorizzabile solo con
# la versione giusta (impronta del contenuto), altrimenti no-store. Lo script li chiede solo da 1200 px, in quiete o al primo
# passaggio sul menu, li inserisce nei settori e segna il percorso corrente con gli id risolti dal server.
# Parte sorgente con mutazioni (sempre); parte -Lab con il browser. Solo ASCII (PS 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]
$passes = 0
function Read-Repo([string]$relativePath) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    return ([IO.File]::ReadAllText($path) -replace "`r`n", "`n")
}
function Check([bool]$condition, [string]$code) {
    if ($condition) { $script:passes++ } else { $script:failures.Add($code) }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    if (-not $text.Contains($old)) { throw ('MUTATION_ANCHOR_MISSING ' + $code) }
    return $text.Replace($old, $new)
}
function Get-Block([string]$text, [string]$start, [string]$end) {
    $i = $text.IndexOf($start)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i + $start.Length)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i + $end.Length)
}

$ver = '20261225-hidden-prices-1a'
$files = @{
    renderer = 'App_Code\CatalogMegaMenuRenderer.vb'; handler = 'App_Code\CatalogMenuFragmentHandler.vb'; ashx = 'catalog-menu.ashx'
    header = 'Public\ui\controls\SiteHeader.ascx'; headerVb = 'Public\ui\controls\SiteHeader.ascx.vb'
    js = 'Public\assets\keepstore\js\ks-page-flags.js'; master = 'Page.master'
}
$src = @{}
foreach ($k in $files.Keys) { $src[$k] = Read-Repo $files[$k] }

function Test-Renderer([string]$r) {
    $items = Get-Block $r 'Public Shared Function RenderSectorItems(' 'End Function'
    $panels = Get-Block $r 'Public Shared Function RenderPanels(' 'End Function'
    return ($items.Contains('If sectorOnPath Then sb.Append(" ks-header-catalog-current-sector")') -and
        $items.Contains('AppendPathAttributes(sb, sectorOnPath, sectorOnPath AndAlso Not scope.HasCategory)') -and
        -not $items.Contains('ks-header-sector-panel') -and -not $items.Contains('Categories') -and
        $panels.Contains("sb.Append(`"<div class='ks-header-sector-panel' data-sector-id='`")") -and
        $panels.Contains("If category.SettoriId = sector.Id Then`n                        sb.Append(`" data-ks-category-id='`")") -and
        $panels.Contains("ks-header-catalog-tipology-link' data-ks-tipology-id='") -and
        -not $panels.Contains('AppendPathAttributes') -and -not $panels.Contains('HttpContext') -and
        $r.Contains('New ConditionalWeakTable(Of List(Of CatalogMenuSector), RenderedPanels)()') -and
        $r.Contains('sha.ComputeHash(Encoding.UTF8.GetBytes(RendererVersion & "|" & If(html, String.Empty)))'))
}
function Test-Handler([string]$h, [string]$ashx) {
    $match = 'If String.Equals(context.Request.QueryString("v"), panels.Version, StringComparison.Ordinal) Then'
    return ($ashx.Contains('<%@ WebHandler Language="VB" Class="CatalogMenuFragmentHandler" %>') -and
        $h.Contains("    Implements IHttpHandler`n`n") -and -not $h.Contains('SessionState') -and -not $h.Contains('Session(') -and
        $h.Contains($match) -and
        $h.Contains("            response.Cache.SetCacheability(HttpCacheability.Public)`n            response.Cache.SetMaxAge(TimeSpan.FromDays(365))") -and
        $h.Contains("        Else`n            SetNoStore(response)`n        End If`n        response.Write(panels.Html)") -and
        $h.Contains('response.AppendHeader("X-Robots-Tag", "noindex, nofollow")') -and
        $h.Contains("            SetNoStore(response)`n            response.StatusCode = 500"))
}
function Test-Header([string]$ascx, [string]$vb) {
    $build = Get-Block $vb 'Private Function BuildDesktopCatalogMegaMenuHtml(' 'End Function'
    return ($ascx.Contains('<div id="ksDesktopCategoryMenu" class="menu-category-menu-container ks-header-catalog-wrapper"<%= DesktopMenuAttributes %>>') -and
        $build.Contains('Return CatalogMegaMenuRenderer.RenderSectorItems(sectors, _headerCurrentScope)') -and
        $vb.Contains('_desktopMenuAttributes = CatalogMegaMenuRenderer.ContainerAttributes(ResolveUrl("~/catalog-menu.ashx") & "?v=" & panels.Version, _headerCurrentScope)') -and
        -not $vb.Contains('ks-header-sector-panel'))
}
function Test-Js([string]$js, [string]$master) {
    $loader = Get-Block $js 'function bindDesktopMegaMenuLoader() {' "`n  function bindMobileCatalogPanels() {"
    return ($loader.Contains("var wide = window.matchMedia('(min-width: 1200px)');") -and
        $loader.Contains('if (state !== 0 || !wide.matches) return;') -and
        $loader.Contains("window.fetch(src, { credentials: 'same-origin' })") -and
        $loader.Contains("if (item && !q(item, ':scope > .ks-header-sector-panel')) item.appendChild(panel);") -and
        $loader.Contains("      markPath();`n      host.setAttribute('data-ks-menu-loaded', '1');") -and
        $loader.Contains("setPath(link, !hasTipology);") -and $loader.Contains("if (tip) setPath(tip, true);") -and
        $loader.Contains("item.addEventListener('mouseenter', load);") -and $loader.Contains('window.requestIdleCallback(load, { timeout: 3000 })') -and
        $js.Contains("    bindCatalogNavigation();`n    bindDesktopMegaMenuLoader();`n") -and
        $master.Contains('js/ks-page-flags.js") %>?v=' + $ver + '"'))
}

Check (Test-Renderer $src.renderer) 'S01 modulo: voci dei settori con percorso, pannelli neutri con gli id, versione = impronta del contenuto'
Check (Test-Handler $src.handler $src.ashx) 'S02 handler: senza sessione, pubblico solo con la versione giusta, altrimenti no-store; noindex; errore no-store'
Check (Test-Header $src.header $src.headerVb) 'S03 testata: settori dal modulo, indirizzo e percorso sul contenitore, nessun pannello nella pagina'
Check (Test-Js $src.js $src.master) 'S04 script: solo da 1200 px, in quiete o al passaggio, inserimento nei settori, percorso; versione in Page.master'

if ($failures.Count -eq 0) {
    function Detected([bool]$stillPasses, [string]$code) { Check (-not $stillPasses) ('MUTATION_DETECTED ' + $code) }
    Detected (Test-Handler (Mutate $src.handler "        Else`n            SetNoStore(response)`n        End If" "        End If" 'M01') $src.ashx) 'M01 versione sbagliata memorizzabile'
    Detected (Test-Js (Mutate $src.js "      markPath();`n      host.setAttribute" "      host.setAttribute" 'M02') $src.master) 'M02 percorso non applicato'
    Detected (Test-Js (Mutate $src.js 'if (state !== 0 || !wide.matches) return;' 'if (state !== 0) return;' 'M03') $src.master) 'M03 prelievo anche sul telefono'
    Detected (Test-Handler (Mutate $src.handler "    Implements IHttpHandler`n" "    Implements IHttpHandler, System.Web.SessionState.IRequiresSessionState`n" 'M04') $src.ashx) 'M04 handler con sessione'
    Detected (Test-Renderer (Mutate $src.renderer "                        sb.Append(`" data-ks-category-id='`")`n" '' 'M05')) 'M05 pannello senza id di categoria'
}

if ($Lab) {
    $before = $failures.Count
    foreach ($k in $files.Keys) {
        $path = Join-Path $LabSite $files[$k]
        $labText = if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllText($path) -replace "`r`n", "`n" } else { '' }
        Check ($labText -eq $src[$k]) ('L00 LAB ' + $files[$k] + ' uguale al repository')
    }
    if ($failures.Count -gt $before) { throw ('LAB_NOT_SYNCED: ' + (($failures | Select-Object -Skip $before) -join '; ')) }
    $baseline = $null
    if ($BaselineFile) { $baseline = [IO.File]::ReadAllText($BaselineFile) | ConvertFrom-Json }

    # Intestazioni del frammento lette con curl (il browser non mostra Set-Cookie).
    $uri = [Uri]$BaseUrl
    $resolve = $uri.Host + ':' + $uri.Port + ':127.0.0.1'
    function Get-Headers([string]$path) {
        $raw = & curl.exe -s -k --resolve $resolve -D - -o NUL ($BaseUrl + $path)
        return (@($raw) -join "`n")
    }
    $homeHtml = (& curl.exe -s -k --resolve $resolve ($BaseUrl)) -join "`n"
    $src0 = [regex]::Match($homeHtml, "data-ks-menu-src='/?(catalog-menu\.ashx\?v=[0-9a-f]{16})'").Groups[1].Value
    Check ($src0 -ne '') ('L01 HOME con l''indirizzo dei pannelli (' + $src0 + ')')
    $good = Get-Headers $src0
    Check ($good -match '(?im)^Cache-Control: public, immutable, max-age=31536000' -and $good -notmatch '(?im)^Set-Cookie' -and $good -match '(?im)^X-Robots-Tag: noindex') ('L02 versione giusta: pubblica, nessun cookie, noindex')
    $bad = Get-Headers 'catalog-menu.ashx?v=0000000000000000'
    Check ($bad -match '(?im)^Cache-Control: no-cache, no-store' -and $bad -notmatch '(?im)^Set-Cookie') ('L03 versione diversa: no-store')

    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    function Open-Page($b, [string]$path) {
        $null = Invoke-KsCdp $b 'Page.bringToFront'
        Open-KsUrl $b ($BaseUrl + $path) | Out-Null; Start-Sleep -Milliseconds 2500
    }
    function Wait-Loaded($b) {
        for ($i = 0; $i -lt 40; $i++) {
            if ([string](Invoke-KsJs $b "(function(){var m=document.getElementById('ksDesktopCategoryMenu');return m&&m.getAttribute('data-ks-menu-loaded')==='1'?'1':'0'})()") -eq '1') { return $true }
            Start-Sleep -Milliseconds 250
        }
        return $false
    }
    $serverJs = "(async function(){var t=await (await fetch(location.href,{credentials:'include'})).text();var d=new DOMParser().parseFromString(t,'text/html');var m=d.getElementById('ksDesktopCategoryMenu');return JSON.stringify({bytes:new Blob([t]).size,menu:m?new Blob([m.outerHTML]).size:-1,panels:m?m.querySelectorAll('.ks-header-sector-panel').length:-1,sectors:m?m.querySelectorAll('.ks-header-catalog-sector-link[href]').length:-1})})()"
    $sigJs = "(function(){var m=document.getElementById('ksDesktopCategoryMenu');return JSON.stringify({links:[].slice.call(m.querySelectorAll('a')).map(function(a){return a.getAttribute('href')+'|'+a.textContent.replace(/\s+/g,' ').trim()+'|'+(a.getAttribute('data-ks-current-path')||'')+'|'+(a.getAttribute('aria-current')||'')}),cur:[].slice.call(m.querySelectorAll('.ks-header-catalog-current-sector')).map(function(l){return l.getAttribute('data-sector-id')})})})()"
    $resJs = "(function(){return JSON.stringify(performance.getEntriesByType('resource').filter(function(e){return /catalog-menu\.ashx/.test(e.name)}).map(function(e){return e.transferSize}))})()"

    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $pages = @('', 'articoli.aspx?q=cavo%20flat', 'articolo.aspx?id=10704', 'carrello.aspx', 'login.aspx')
        if ($baseline) { $pages += @([string]$baseline.catUrl, [string]$baseline.tipUrl) }
        $transfers = New-Object System.Collections.Generic.List[string]
        foreach ($p in $pages) {
            $tag = if ($p -eq '') { 'home' } else { $p }
            Open-Page $b $p
            $s = ([string](Invoke-KsJs $b $serverJs)) | ConvertFrom-Json
            Check ($s.panels -eq 0 -and $s.sectors -ge 1 -and $s.menu -lt 20000) ('L04 ' + $tag + ' HTML senza pannelli (' + $s.bytes + ' B, menu ' + $s.menu + ' B, settori ' + $s.sectors + ')')
            Check (Wait-Loaded $b) ('L05 ' + $tag + ' pannelli inseriti')
            $transfers.Add([string](Invoke-KsJs $b $resJs))
            if ($baseline) {
                $key = if ($p -eq '') { 'home' } else { $p }
                $prop = $baseline.PSObject.Properties[$key]
                if ($prop) {
                    $now = ([string](Invoke-KsJs $b $sigJs)) | ConvertFrom-Json
                    $old = ([string]$prop.Value) | ConvertFrom-Json
                    $same = (@($now.links) -join "`n") -ceq (@($old.links) -join "`n") -and (@($now.cur) -join ',') -eq (@($old.cur) -join ',')
                    Check $same ('L06 ' + $tag + ' menu uguale alla stable (' + @($now.links).Count + ' link contro ' + @($old.links).Count + '; correnti: ' + ((@($now.links) | Where-Object { $_.Split('|')[2] }) -join ' / ') + ')')
                }
            }
        }
        # Prima pagina: scaricato dalla rete; pagine successive: dalla cache del browser (0 byte trasferiti).
        $first = @(([string]$transfers[0]) | ConvertFrom-Json)
        $later = @($transfers | Select-Object -Skip 1 | ForEach-Object { @(([string]$_) | ConvertFrom-Json) } | ForEach-Object { $_ })
        Check ($first.Count -eq 1 -and $first[0] -gt 0 -and $later.Count -eq ($transfers.Count - 1) -and @($later | Where-Object { $_ -ne 0 }).Count -eq 0) ('L07 una sola richiesta di rete in ' + $transfers.Count + ' pagine (' + ($transfers -join ' ') + ')')
        # Passaggio vero del mouse su un settore che non e il primo: si vede il suo pannello.
        $null = Invoke-KsJs $b "(function(){window.scrollTo(0,0);return 1})()"
        $pos = [string](Invoke-KsJs $b "(function(){var t=document.querySelector('.ks-header-catalog-trigger').getBoundingClientRect();return Math.round(t.left+t.width/2)+','+Math.round(t.top+t.height/2)})()")
        $xy = $pos.Split(','); $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [int]$xy[0]; y = [int]$xy[1] }
        Start-Sleep -Milliseconds 600
        $pos = [string](Invoke-KsJs $b "(function(){var l=document.querySelectorAll('#ksDesktopCategoryMenu .ks-header-catalog-sector')[2];var r=l.querySelector('a').getBoundingClientRect();return Math.round(r.left+r.width/2)+','+Math.round(r.top+r.height/2)+','+l.getAttribute('data-sector-id')})()")
        $xy = $pos.Split(','); $null = Invoke-KsCdp $b 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = [int]$xy[0]; y = [int]$xy[1] }
        Start-Sleep -Milliseconds 600
        $shown = [string](Invoke-KsJs $b "(function(){return [].slice.call(document.querySelectorAll('#ksDesktopCategoryMenu .ks-header-sector-panel')).filter(function(p){return getComputedStyle(p).display!=='none'}).map(function(p){return p.getAttribute('data-sector-id')}).join(',')})()")
        Check ($shown -eq $xy[2]) ('L08 passaggio sul terzo settore: pannello ' + $xy[2] + ' visibile (' + $shown + ')')
    } finally { Stop-KsBrowser $b }

    # Frammento bloccato: i settori restano link utilizzabili e nessun pannello compare.
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        $null = Invoke-KsCdp $b 'Network.enable' @{}
        $null = Invoke-KsCdp $b 'Network.setBlockedURLs' @{ urls = @('*catalog-menu.ashx*') }
        Open-Page $b ''
        Start-Sleep -Seconds 3
        $state = [string](Invoke-KsJs $b "(function(){var m=document.getElementById('ksDesktopCategoryMenu');return (m.getAttribute('data-ks-menu-loaded')||'-')+'|'+m.querySelectorAll('.ks-header-sector-panel').length+'|'+m.querySelectorAll('.ks-header-catalog-sector-link[href]').length})()")
        Check ($state -match '^-\|0\|[1-9][0-9]*$') ('L09 frammento bloccato: settori cliccabili, nessun pannello (' + $state + ')')
    } finally { Stop-KsBrowser $b }

    # Telefono: nessuna richiesta dei pannelli del computer; l'albero del telefono (SITE-PERF-2B3, ?m=1) si scarica in quiete
    # ma entra nella pagina solo all'apertura del menu (STOREFRONT-PHONE-MENU-1A).
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 390 -Height 844 -Mobile
    try {
        Open-Page $b ''
        Start-Sleep -Seconds 5
        $r = [string](Invoke-KsJs $b "(function(){return JSON.stringify(performance.getEntriesByType('resource').filter(function(e){return /catalog-menu\.ashx/.test(e.name)&&!/[?&]m=1(&|$)/.test(e.name)}).map(function(e){return e.transferSize}))})()")
        $m = [string](Invoke-KsJs $b "(function(){return document.querySelectorAll('#ks-mobile-catalog-root a').length+'|'+(document.getElementById('ksDesktopCategoryMenu').getAttribute('data-ks-menu-loaded')||'-')+'|'+(document.getElementById('ks-mobile-catalog-root').getAttribute('data-ks-menu-loaded')||'-')+'|'+performance.getEntriesByType('resource').filter(function(e){return /catalog-menu\.ashx\?m=1(&|$)/.test(e.name)}).length})()")
        Check ($r -eq '[]' -and $m -match '^[1-9][0-9]*\|-\|-\|1$') ('L10 390: nessun pannello del computer, albero del telefono scaricato e fuori dalla pagina (' + $r + ' ' + $m + ')')
    } finally { Stop-KsBrowser $b }
}

if ($failures.Count -gt 0) {
    Write-Output ('SITE_PERF_2B_FAIL passes=' + $passes + ' failures=' + $failures.Count)
    $failures | ForEach-Object { Write-Output (' - ' + $_) }
    exit 1
}
Write-Output ('SITE_PERF_2B_PASS checks=' + $passes)
