[CmdletBinding()]
param([switch]$SkipMutants)

# PRIVACY-COOKIE-BANNER-1B - catalogo dei cookie e degli archivi del browser (App_Code\KeepStoreCookieCatalog.vb) e sezione cookie di privacy.aspx.
# (A) prova unitaria: KeepStoreConsent.vb + KeepStoreContentSecurityPolicy.vb + KeepStoreMetaPixel.vb + KeepStoreCookieCatalog.vb + Tools\CookieCatalogHarness.vb.
# (B) oracolo dal SORGENTE (non dal catalogo): scritture di cookie e di archivi del browser contate per file; ogni nome letterale scritto deve avere una voce;
#     ogni voce deve esistere nel sorgente. Una scrittura nuova senza voce fa diventare rossa la prova. (C) controlli su privacy.aspx(.vb) e consent.aspx.vb. (D) mutanti.
# Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n") }
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsCookieCat-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null

$unitKeys = @('con', 'csp', 'px', 'cat')
$src = @{
    con = Read-Repo 'App_Code\KeepStoreConsent.vb'
    csp = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'
    px = Read-Repo 'App_Code\KeepStoreMetaPixel.vb'
    cat = Read-Repo 'App_Code\KeepStoreCookieCatalog.vb'
    host = Read-Repo 'App_Code\KeepStoreConsentHost.vb'
    priv = Read-Repo 'privacy.aspx'
    privvb = Read-Repo 'privacy.aspx.vb'
    cons = Read-Repo 'consent.aspx.vb'
}

function Run-Unit($set, [string]$mode) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    $files = @()
    foreach ($k in $unitKeys) { $f = Join-Path $dir ($k + '.vb'); [IO.File]::WriteAllText($f, $set[$k], $utf8); $files += $f }
    $exe = Join-Path $dir 'h.exe'
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Web.dll /reference:System.Configuration.dll $files (Join-Path $PSScriptRoot 'CookieCatalogHarness.vb') 2>&1
        if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Fails = @(); Code = 1; Lines = @(); Text = ($out -join "`n") } }
        $lines = @(& $exe $mode 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $prev }
    return [pscustomobject]@{ Compiled = $true; Fails = @($lines | Where-Object { $_ -like 'FAIL *' }); Code = $code; Lines = $lines; Text = '' }
}

# Scritture di cookie e archivi nel sorgente del sito (librerie esterne escluse), per file. Aggiornare questa tabella SOLO insieme al catalogo.
$expectedWrites = [ordered]@{
    'App_Code\AntiCsrfPage.vb' = '2,0'; 'App_Code\KeepStoreConsent.vb' = '6,0'; 'App_Code\KeepStoreSignInSessionRenew.vb' = '3,0'; 'App_Code\KeepStoreStaySignedInWeb.vb' = '5,0'
    'App_Code\PersistentAnonymousCartLifecycleService.vb' = '3,0'; 'App_Code\PersistentAnonymousCartLoginMergeService.vb' = '2,0'; 'App_Code\PersistentAnonymousCartMutationActivation.vb' = '2,0'
    'Page.master.vb' = '2,0'; 'articolo.aspx.vb' = '4,0'; 'listino-catalogo.aspx' = '0,1'; 'listino-catalogo.aspx.vb' = '2,0'; 'login.aspx.vb' = '2,0'
    'Public\assets\keepstore\js\cart-ui.js' = '0,1'; 'Public\assets\keepstore\js\catalog-product-flow.js' = '0,1'; 'Public\assets\keepstore\js\checkout-ui.js' = '0,4'
    'Public\assets\keepstore\js\keepstore-cart-state.js' = '0,2'; 'Public\assets\keepstore\js\keepstore-product.js' = '0,1'; 'Public\assets\keepstore\js\keepstore-recently-viewed.js' = '0,2'
    'Public\assets\keepstore\js\ks-checkout-place.js' = '0,1'; 'Public\assets\keepstore\js\ks-page-flags.js' = '0,2'; 'Public\assets\keepstore\js\main.js' = '0,1'
}
$skipDirs = '^(\.claude|Tools|Database Taikun|\.git|bin|obj|App_Data|docs|\.vs|\.ai-review|\.vscode)(\\|$)'
function Get-SiteSources([string]$root) {
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue)) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\')
        if ($rel -match $skipDirs) { continue }
        $low = $f.Name.ToLowerInvariant()
        $isServer = $low -match '\.(vb|aspx|master|ascx|ashx|asax)$'
        $isJs = $low.EndsWith('.js') -and -not $low.EndsWith('.min.js') -and $low -notmatch 'sibforms' -and $rel.StartsWith('Public\assets\keepstore\js\')
        if (-not ($isServer -or $isJs)) { continue }
        $list.Add([pscustomobject]@{ Rel = $rel; Text = ([IO.File]::ReadAllText($f.FullName, $utf8)); Server = $isServer })
    }
    return $list
}
function Get-OracleFailures($sources, [string[]]$catalogKeys, $expected) {
    $f = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    $allText = New-Object System.Text.StringBuilder
    foreach ($s in $sources) {
        [void]$allText.Append($s.Text)
        $n = 0
        if ($s.Server) { $n = [regex]::Matches($s.Text, 'New HttpCookie\(|Response\.Cookies\.(?:Set|Add)\(|Cookies\.Add\(').Count }
        $m = [regex]::Matches($s.Text, '\.setItem\(|document\.cookie\s*=').Count
        if ($n -eq 0 -and $m -eq 0) { continue }
        $seen[$s.Rel] = $true
        $got = ([string]$n) + ',' + ([string]$m)
        if (-not $expected.Contains($s.Rel)) { $f.Add('scritture nuove senza voce nel catalogo: ' + $s.Rel + ' (' + $got + ')') }
        elseif ($expected[$s.Rel] -ne $got) { $f.Add('scritture cambiate: ' + $s.Rel + ' attese ' + $expected[$s.Rel] + ' trovate ' + $got) }
        foreach ($mm in [regex]::Matches($s.Text, 'New HttpCookie\("([^"]+)"|CookieName As String = "([^"]+)"|setItem\(\s*[''"]([^''"]+)[''"]')) {
            $name = ''
            foreach ($gi in 1..3) { if ($mm.Groups[$gi].Success) { $name = $mm.Groups[$gi].Value } }
            if ($name -eq '__ks_rv_test__' -or $name -eq 'Password') { continue }
            $covered = $false
            foreach ($k in $catalogKeys) { if ($name -eq $k -or ($k.EndsWith(':') -and $name.StartsWith($k))) { $covered = $true } }
            if (-not $covered) { $f.Add('nome scritto senza voce nel catalogo: ' + $name + ' in ' + $s.Rel) }
        }
    }
    foreach ($k in $expected.Keys) { if (-not $seen.ContainsKey($k)) { $f.Add('scritture attese ma non trovate: ' + $k) } }
    $blob = $allText.ToString()
    foreach ($k in $catalogKeys) { if (-not $blob.Contains($k)) { $f.Add('voce del catalogo senza riscontro nel sorgente: ' + $k) } }
    return $f
}

function Get-PageFailures($s) {
    $f = New-Object System.Collections.Generic.List[string]
    if ($s.priv -notmatch '<%@ Page Language="VB" MasterPageFile="~/Page.master" AutoEventWireup="false" CodeFile="privacy.aspx.vb" Inherits="privacy" %>') { $f.Add('privacy.aspx: code-behind') }
    foreach ($g in @('<asp:Literal ID="litOwner" runat="server" EnableViewState="false" />', '<asp:Literal ID="litCookieCatalog" runat="server" EnableViewState="false" />', '__Host-KeepStoreStay', 'creato soltanto se, nella pagina di accesso, scegli', '<h1 class="title ks-page-title">Privacy Policy</h1>')) {
        if (-not $s.priv.Contains($g)) { $f.Add('privacy.aspx deve contenere: ' + $g) }
    }
    if ([regex]::Matches($s.priv, '<h1').Count -ne 1) { $f.Add('privacy.aspx: un solo h1') }
    foreach ($g in @('Dim scopes As String = KeepStoreConsentHost.ActiveScopesForHost(Context)',
                     'If scopes.Length > 0 Then manageHref = KeepStoreConsent.ManageHref(ResolveUrl("~/consent.aspx"), Request.RawUrl)',
                     'If legal IsNot Nothing AndAlso legal.CompanyId = tenant.CompanyId Then',
                     'litCookieCatalog.Text = KeepStoreCookieCatalog.BuildSectionHtml(scopes, manageHref)',
                     'litOwner.Text = KeepStoreCookieCatalog.BuildOwnerHtml(')) {
        if (-not $s.privvb.Contains($g)) { $f.Add('privacy.aspx.vb deve contenere: ' + $g) }
    }
    if ($s.privvb -match '(?i)Session\(') { $f.Add('privacy.aspx.vb: nessun dato dalla sessione (solo l azienda dell host)') }
    if (-not $s.cons.Contains('Dim active As String = KeepStoreConsentHost.ActiveScopesForHost(context)')) { $f.Add('consent.aspx.vb usa la regola condivisa') }
    if ($s.cons -match 'Private Shared Function ActiveScopesForHost') { $f.Add('consent.aspx.vb: nessuna copia della regola') }
    foreach ($g in @('If KeepStoreMetaPixel.IsEnabled() Then pixelId = KeepStoreMetaPixelData.PixelIdForCompany(tenant.CompanyId)', 'If KeepStoreTikTokPixel.IsEnabled() Then tiktokPixelId = KeepStoreTikTokPixelData.PixelIdForCompany(tenant.CompanyId)', 'Return KeepStoreConsent.ScopesFor(pixelId, merchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokPixelId:=tiktokPixelId)')) {
        if (-not $s.host.Contains($g)) { $f.Add('KeepStoreConsentHost deve contenere: ' + $g) }
    }
    if (($s.cat + $s.privvb + $s.host) -match '[^\x00-\x7F]') { $f.Add('sorgenti VB solo ASCII (accenti come entita HTML)') }
    if (($s.cat + $s.privvb) -match '(?i)taikun|webaffare') { $f.Add('nessun cliente nel codice condiviso') }
    return $f
}

function Get-KeysFromUnit($set) {
    $r = Run-Unit $set 'keys'
    if (-not $r.Compiled) { return $null }
    return @($r.Lines | Where-Object { $_ -like 'KEY *' } | ForEach-Object { $_.Substring(4) })
}

try {
    Write-Host '(A) prova unitaria'
    $r = Run-Unit $src ''
    if (-not $r.Compiled) { Add-Failure ('la prova non compila: ' + $r.Text) }
    else {
        foreach ($l in $r.Lines) { Write-Host ('  ' + $l) }
        if ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { Add-Failure ('prova unitaria: ' + $r.Fails.Count + ' fallimenti') }
    }
    Write-Host '(B) oracolo dal sorgente'
    $sources = Get-SiteSources $repo
    $keys = Get-KeysFromUnit $src
    if ($null -eq $keys) { Add-Failure 'chiavi del catalogo non lette' } else {
        foreach ($x in @(Get-OracleFailures $sources $keys $expectedWrites)) { Add-Failure $x }
    }
    Write-Host '(C) pagine'
    foreach ($x in @(Get-PageFailures $src)) { Add-Failure $x }
    if ($failures.Count -eq 0) { Write-Host '  ok   sorgente e pagine' }

    $mutants = @(
        @('voce-tolta-dal-catalogo', 'cat', 'New KeepStoreCookieEntry("ks_compare_products"', 'New KeepStoreCookieEntry("ks_compare_productz"'),
        @('consenso-365-giorni', 'cat', '"183 giorni (6 mesi)"', '"365 giorni"'),
        @('terzi-sempre-presenti', 'cat', 'If e.Scope.Length = 0 OrElse scopes.IndexOf(e.Scope(0)) >= 0 Then result.Add(e)', 'result.Add(e)'),
        @('testo-meta-copiato', 'cat', 'KeepStoreConsent.PurposeText("m"c)', '"Con il tuo consenso usiamo il pixel di Meta."'),
        @('link-anche-senza-finalita', 'cat', 'If manageHref IsNot Nothing AndAlso manageHref.Length > 0 Then', 'If manageHref IsNot Nothing Then'),
        @('titolare-non-codificato', 'cat', 'HttpUtility.HtmlEncode(holder)', 'holder'),
        @('titolare-inventato', 'cat', 'Return "<p class=""text-main-2"">I dati sono trattati dal titolare del sito.', 'Return "<p class=""text-main-2"">I dati sono trattati da KeepStore S.r.l.'),
        @('nome-utente-senza-uscita', 'cat', ' Resta anche dopo &laquo;Esci&raquo;', ''),
        @('profilo-di-altra-azienda', 'privvb', 'If legal IsNot Nothing AndAlso legal.CompanyId = tenant.CompanyId Then', 'If legal IsNot Nothing Then'),
        @('privacy-link-senza-finalita', 'privvb', 'If scopes.Length > 0 Then manageHref', 'manageHref'),
        @('endpoint-regola-copiata', 'cons', 'Dim active As String = KeepStoreConsentHost.ActiveScopesForHost(context)', 'Dim active As String = "msw"'),
        @('host-meta-senza-interruttore', 'host', 'If KeepStoreMetaPixel.IsEnabled() Then pixelId', 'pixelId')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(D) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $name = $m[0]; $file = $m[1]; $find = $m[2]; $rep = $m[3]
            $cur = @{}; foreach ($k in $src.Keys) { $cur[$k] = $src[$k] }
            if (-not $cur[$file].Contains($find)) { Add-Failure ('mutante ' + $name + ': testo da mutare non trovato'); continue }
            $cur[$file] = $cur[$file].Replace($find, $rep)
            $dead = $false
            if ($unitKeys -contains $file) {
                $mr = Run-Unit $cur ''
                if (-not $mr.Compiled) { Add-Failure ('mutante ' + $name + ' non compila (uccisione falsa)'); continue }
                if ($mr.Fails.Count -gt 0 -or $mr.Code -ne 0) { $dead = $true }
                if (-not $dead) {
                    $mk = Get-KeysFromUnit $cur
                    if (@(Get-OracleFailures $sources $mk $expectedWrites).Count -gt 0) { $dead = $true }
                }
            }
            if (-not $dead -and @(Get-PageFailures $cur).Count -gt 0) { $dead = $true }
            if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $name + ' ucciso') } else { Add-Failure ('mutante ' + $name + ' SOPRAVVISSUTO') }
        }
        # scrittura nuova in un file JavaScript senza voce nel catalogo
        $fake = @($sources | ForEach-Object { $_ })
        $fake += [pscustomobject]@{ Rel = 'Public\assets\keepstore\js\nuovo.js'; Text = "localStorage.setItem('ks_nuovo', '1');"; Server = $false }
        if (@(Get-OracleFailures $fake $keys $expectedWrites).Count -gt 0) { $killed++; Write-Host '  ok   mutante scrittura-nuova-senza-voce ucciso' } else { Add-Failure 'mutante scrittura-nuova-senza-voce SOPRAVVISSUTO' }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + ($mutants.Count + 1))
    }
}
finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($failures.Count -gt 0) { Write-Host ('COOKIE_CATALOG FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'COOKIE_CATALOG PASS'
