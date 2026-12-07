[CmdletBinding()]
param(
    # Prove nel browser sul sito del LAB (1280 px, carrello ospite nuovo).
    [switch]$Lab,
    [string]$BaseUrl = 'https://www.taikun.it:18843/',
    # Fotografia della stable: con -CaptureBaseline si scrive (sito LAB con i file della stable), altrimenti si confronta.
    [string]$BaselineFile = '',
    [switch]$CaptureBaseline
)

# SITE-PERF-2B2 - ViewState dell'intestazione e del carrello laterale (07/12/2026).
# Prima (LAB, stable c8c99d1b): i due elenchi "Ambito di ricerca" (product_cat e product_cat_mobile, 153 voci ciascuno) finivano
# interi nel ViewState di ogni pagina (circa 18,5 KB dei 21,4 KB della HOME, 24,7 KB in base64, rimandati al server a ogni
# postback) e ogni riga del carrello laterale aggiungeva circa 2,8 KB. Ora gli elenchi hanno il ViewState spento e si legano in
# OnInit a ogni richiesta (le voci ci sono prima di LoadPostData, Cerca legge ancora la scelta inviata); il carrello laterale,
# riscritto a ogni richiesta in PreRender, ha il ViewState spento. Solo ASCII: Windows PowerShell 5.1 legge i file senza BOM come ANSI.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
function Read-Repo([string]$relativePath) { return ([IO.File]::ReadAllText((Join-Path $repoRoot $relativePath)) -replace "`r`n", "`n") }
$script:failures = 0
function Check([bool]$condition, [string]$code) {
    if ($condition) { Write-Output ('PASS ' + $code) } else { Write-Output ('FAIL ' + $code); $script:failures++ }
}
function Mutate([string]$text, [string]$old, [string]$new, [string]$code) {
    $out = $text.Replace($old, $new)
    if ($out -eq $text) { throw ('MUTATION_NOT_APPLIED=' + $code) }
    return $out
}
function Get-Block([string]$text, [string]$header, [string]$end) {
    $i = $text.IndexOf($header)
    if ($i -lt 0) { return '' }
    $j = $text.IndexOf($end, $i)
    if ($j -lt 0) { return '' }
    return $text.Substring($i, $j - $i)
}

# ---- Controlli di sorgente ----
$listDesktop = '<asp:DropDownList ID="product_cat" runat="server" ClientIDMode="AutoID" EnableViewState="false" CssClass="dropdown_product_cat ks-search-category-select" />'
$listMobile = '<asp:DropDownList ID="product_cat_mobile" runat="server" ClientIDMode="Static" EnableViewState="false" CssClass="dropdown_product_cat ks-search-category-select" form="ksMobileSearchForm" />'
$miniCart = '<ks:MiniCart ID="MiniCart1" runat="server" EnableViewState="false" />'
$initCall = '        BindSearchCategories(HeaderCatalogMenu())'
$dataMenu = '        Dim catalogMenu As List(Of CatalogMenuSector) = HeaderCatalogMenu()'
function Test-Source([string]$ascx, [string]$vb, [string]$master) {
    $errors = New-Object System.Collections.Generic.List[string]
    if (-not $ascx.Contains($listDesktop)) { $errors.Add('S01 elenco del computer con ViewState') }
    if (-not $ascx.Contains($listMobile)) { $errors.Add('S01 elenco del telefono con ViewState') }
    if (-not $master.Contains($miniCart)) { $errors.Add('S02 carrello laterale con ViewState') }
    $init = Get-Block $vb '    Protected Overrides Sub OnInit(ByVal e As EventArgs)' "`n    End Sub"
    if ($init -eq '' -or -not $init.Contains($initCall)) { $errors.Add('S03 elenchi non legati in OnInit') }
    if ($init.Contains('IsPostBack')) { $errors.Add('S03 legame condizionato al GET') }
    if (-not $init.Contains('MyBase.OnInit(e)')) { $errors.Add('S03 OnInit senza MyBase.OnInit') }
    $data = Get-Block $vb '    Private Sub BindHeaderData()' "`n    End Sub"
    if ($data.Contains('BindSearchCategories(')) { $errors.Add('S03 elenchi legati anche al GET') }
    if ([regex]::Matches($vb, 'BindSearchCategories\(').Count -ne 2) { $errors.Add('S03 BindSearchCategories chiamato altrove') }
    $load = Get-Block $vb '    Protected Sub Page_Load(' "`n    End Sub"
    if ($load.Contains('BindSearchCategories(')) { $errors.Add('S03 elenchi legati nel Load') }
    return $errors
}

$ascx = Read-Repo 'Public/ui/controls/SiteHeader.ascx'
$vb = Read-Repo 'Public/ui/controls/SiteHeader.ascx.vb'
$master = Read-Repo 'Page.master'
$e = @(Test-Source $ascx $vb $master)
foreach ($x in $e) { Write-Output ('  ' + $x) }
Check ($e.Count -eq 0) 'S01-S03 sorgente'
if ($e.Count -eq 0) {
    $mutants = [ordered]@{
        'M01 elenco del computer con ViewState' = { param($a, $v, $m) @((Mutate $a ' ClientIDMode="AutoID" EnableViewState="false" ' ' ClientIDMode="AutoID" ' 'M01'), $v, $m) }
        'M02 elenco del telefono con ViewState' = { param($a, $v, $m) @((Mutate $a ' ClientIDMode="Static" EnableViewState="false" CssClass="dropdown_product_cat' ' ClientIDMode="Static" CssClass="dropdown_product_cat' 'M02'), $v, $m) }
        'M03 carrello laterale con ViewState' = { param($a, $v, $m) @($a, $v, (Mutate $m $miniCart '<ks:MiniCart ID="MiniCart1" runat="server" />' 'M03')) }
        'M04 elenchi solo in OnInit vuoto' = { param($a, $v, $m) @($a, (Mutate $v ($initCall + "`n") '' 'M04'), $m) }
        'M05 legame solo al GET' = { param($a, $v, $m) @($a, (Mutate $v ($initCall + "`n") ('        If Not IsPostBack Then' + "`n" + $initCall + "`n        End If`n") 'M05'), $m) }
        'M06 legame di nuovo nel GET del Load' = { param($a, $v, $m) @($a, (Mutate $v ($dataMenu + "`n") ($dataMenu + "`n        BindSearchCategories(catalogMenu)`n") 'M06'), $m) }
        'M07 legame nel Page_Load' = { param($a, $v, $m) @($a, (Mutate $v "        BindLogo()`n        BindAccountLinks()`n" ("        BindLogo()`n" + $initCall + "`n        BindAccountLinks()`n") 'M07'), $m) }
        'M08 OnInit senza MyBase' = { param($a, $v, $m) @($a, (Mutate $v "        MyBase.OnInit(e)`n" '' 'M08'), $m) }
    }
    foreach ($name in $mutants.Keys) {
        $mm = & $mutants[$name] $ascx $vb $master
        Check (@(Test-Source $mm[0] $mm[1] $mm[2]).Count -gt 0) ('mutante respinto: ' + $name)
    }
}

# ---- Prove sul LAB ----
if ($Lab) {
    # Il test aggiunge righe al carrello: solo il sito del LAB (host mappato su 127.0.0.1, porta 18843).
    if ($BaseUrl -ne 'https://www.taikun.it:18843/') { throw ('LAB_ONLY: BaseUrl non consentito ' + $BaseUrl) }
    if ($CaptureBaseline -eq $false -and -not (Test-Path -LiteralPath $BaselineFile)) { throw 'BASELINE_MISSING' }
    . (Join-Path $PSScriptRoot 'KeepStoreBrowserDriver.ps1')
    $pages = [ordered]@{ home = ''; sector = 'articoli.aspx?st=11'; category = 'articoli.aspx?st=11&ct=127'; product = 'articolo.aspx?id=20063' }
    $vsJs = "(function(){var v=(document.getElementById('__VIEWSTATE')||{value:''}).value;var d='';try{d=atob(v)}catch(x){};return JSON.stringify({len:v.length,lists:d.split('Tutti i settori').length-1})})()"
    $selJs = "(function(){return [].slice.call(document.querySelectorAll('select.ks-search-category-select')).map(function(s){return s.id+'#'+s.name.length+'#'+[].slice.call(s.options).map(function(o){return (o.selected?'*':'')+o.value+'='+o.text}).join('|')}).join('\n')})()"
    $miniJs = "(function(){var c=document.getElementById('ksMiniCartCanvas');if(!c)return '';return c.innerHTML.replace(/requestId=[0-9a-f]{32}/g,'requestId=X').replace(/rowId=[0-9]+/g,'rowId=R').replace(/ksMiniQty_[0-9]+/g,'ksMiniQty_R').replace(/\s+/g,' ').trim()})()"
    $cartJs = "[].slice.call(document.querySelectorAll('#ksMiniCartCanvas [data-ks-mini-quantity]')).map(function(e){return e.getAttribute('data-ks-id')+'x'+e.getAttribute('data-ks-quantity')}).sort().join(',')"
    # Telefono, promozione della spedizione ed e-mail: legati solo al GET, dopo un postback li conserva il ViewState dell'intestazione.
    $contactsJs = "(function(){var p=document.querySelector('[id`$=hlSupportPhoneTop]'),m=document.querySelector('[id`$=hlSupportEmailHeader]');return (p?p.closest('div').innerHTML:'NOPHONE').replace(/\s+/g,' ').trim()+'|'+(m?m.outerHTML:'NOMAIL').replace(/\s+/g,' ').trim()})()"
    $snap = [ordered]@{}
    $b = Start-KsBrowser -LoopbackHosts @('www.taikun.it') -Width 1280 -Height 900
    try {
        foreach ($k in $pages.Keys) {
            Open-KsUrl $b ($BaseUrl + $pages[$k]) | Out-Null; Start-Sleep -Milliseconds 900
            $vs = [string](Invoke-KsJs $b $vsJs) | ConvertFrom-Json
            $snap['sel_' + $k] = [string](Invoke-KsJs $b $selJs)
            $snap['vs_' + $k] = $vs.len
            Write-Output ("  INFO $k viewstate " + $vs.len + ' elenchi ' + $vs.lists)
            if (-not $CaptureBaseline) { Check ($vs.lists -eq 0) ("LAB L01 $k elenchi fuori dal ViewState") }
            else { Check ($vs.lists -eq 2) ("LAB B01 $k la stable ha i due elenchi nel ViewState (il controllo L01 morde)") }
        }
        # Tre righe nel carrello dal catalogo, poi la HOME.
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=11&disponibile=1') | Out-Null; Start-Sleep -Milliseconds 900
        $null = Invoke-KsJs $b "(function(){[].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled}).slice(0,3).forEach(function(c){if(!c.checked)c.click()});var btn=document.getElementById('MainContent_btnAggiungiSelezionati');btn.form.requestSubmit(btn);return 1})()"
        Start-Sleep -Milliseconds 2200; Wait-KsLoad $b
        Open-KsUrl $b $BaseUrl | Out-Null; Start-Sleep -Milliseconds 900
        $vsCart = [string](Invoke-KsJs $b $vsJs) | ConvertFrom-Json
        $snap['cart'] = [string](Invoke-KsJs $b $cartJs)
        $snap['mini_get'] = [string](Invoke-KsJs $b $miniJs)
        Write-Output ('  INFO home con 3 righe viewstate ' + $vsCart.len + ' carrello ' + $snap['cart'])
        Check (@($snap['cart'].Split(',') | Where-Object { $_ -match 'x1$' }).Count -eq 3) ("LAB L00 tre righe nel carrello '" + $snap['cart'] + "'")
        if (-not $CaptureBaseline) { Check (($vsCart.len - $snap['vs_home']) -lt 600) ('LAB L02 carrello laterale fuori dal ViewState (' + $snap['vs_home'] + ' -> ' + $vsCart.len + ')') }
        # Postback del catalogo che non fa redirect (rifiuto per giacenza): carrello laterale e elenchi uguali.
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=11&ct=127') | Out-Null; Start-Sleep -Milliseconds 900
        $snap['contacts_get'] = [string](Invoke-KsJs $b $contactsJs)
        $null = Invoke-KsJs $b "(function(){var c=[].slice.call(document.querySelectorAll('input[type=checkbox][id*=CheckBox_SelezioneMultipla]')).filter(function(c){return !c.disabled})[0];if(!c.checked)c.click();document.getElementById(c.id.replace('CheckBox_SelezioneMultipla','tbQuantita')).value='9999';var btn=document.getElementById('MainContent_btnAggiungiSelezionati');btn.form.requestSubmit(btn);return 1})()"
        Start-Sleep -Milliseconds 2200; Wait-KsLoad $b; Start-Sleep -Milliseconds 500
        $snap['mini_post'] = [string](Invoke-KsJs $b $miniJs)
        $snap['sel_post'] = [string](Invoke-KsJs $b $selJs)
        $snap['contacts_post'] = [string](Invoke-KsJs $b $contactsJs)
        $snap['fb_post'] = [string](Invoke-KsJs $b "((document.getElementById('MainContent_lblMultiSelectFeedback')||{}).textContent||'').trim()")
        # Postback di riserva della ricerca (senza lo script della ricerca): ambito scelto nell'elenco del computer e testo.
        $snap['search_post'] = [string](Invoke-KsJs $b "(function(){var s=document.querySelector('select.ks-search-category-select:not(#product_cat_mobile)');s.selectedIndex=3;document.getElementById('tbCerca').value='cavo';window.__ks_expect=s.options[3].value;sessionStorage.setItem('ks_expect',s.options[3].value);__doPostBack('ctl00`$HeaderContent`$SiteHeader1`$btnSearch','');return 1})()")
        Start-Sleep -Milliseconds 2500; Wait-KsLoad $b
        $expect = [string](Invoke-KsJs $b "sessionStorage.getItem('ks_expect')")
        $snap['search_url'] = ([string](Invoke-KsJs $b 'location.pathname+location.search')) -replace '^/', ''
        $snap['search_expect'] = $expect
        # Stessa ricerca di riserva con "Tutti i settori" su una pagina con ambito nella query (la scelta inviata vince sulla query).
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?st=11&ct=127') | Out-Null; Start-Sleep -Milliseconds 900
        $null = Invoke-KsJs $b "(function(){var s=document.querySelector('select.ks-search-category-select:not(#product_cat_mobile)');s.selectedIndex=0;document.getElementById('tbCerca').value='cavo';__doPostBack('ctl00`$HeaderContent`$SiteHeader1`$btnSearch','');return 1})()"
        Start-Sleep -Milliseconds 2500; Wait-KsLoad $b
        $snap['search_all_url'] = ([string](Invoke-KsJs $b 'location.pathname+location.search')) -replace '^/', ''
        # Ricerca del telefono (modulo GET ksms=1) con ambito.
        Open-KsUrl $b ($BaseUrl + 'articoli.aspx?ksms=1&ctl00%24HeaderContent%24SiteHeader1%24product_cat_mobile=' + [uri]::EscapeDataString($expect) + '&ctl00%24HeaderContent%24SiteHeader1%24tbCercaMobile=cavo') | Out-Null; Start-Sleep -Milliseconds 900
        $snap['mobile_url'] = ([string](Invoke-KsJs $b 'location.pathname+location.search')) -replace '^/', ''
    } finally { Stop-KsBrowser $b }

    if ($CaptureBaseline) {
        ($snap | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath $BaselineFile -Encoding UTF8
        Write-Output ('BASELINE_WRITTEN=' + $BaselineFile)
    } else {
        ($snap | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath ($BaselineFile + '.last.json') -Encoding UTF8
        $base = Get-Content -LiteralPath $BaselineFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($k in $pages.Keys) {
            Check ($snap['sel_' + $k] -eq $base.('sel_' + $k)) ("LAB L03 $k elenchi uguali alla stable")
            Write-Output ("  INFO $k viewstate stable " + $base.('vs_' + $k) + ' -> ' + $snap['vs_' + $k])
        }
        Check ($snap['mini_get'] -eq $base.mini_get -and $snap['cart'] -eq $base.cart) 'LAB L04 carrello laterale (GET) uguale alla stable'
        Check ($snap['mini_post'] -eq $base.mini_post -and $snap['mini_post'].Length -gt 0) 'LAB L05 carrello laterale dopo un postback uguale alla stable'
        # Sulla stable, dopo un postback, l'elenco del telefono (fuori dal modulo principale) perdeva l'ambito della pagina e
        # tornava a "Tutti i settori"; ora resta uguale al GET della stessa pagina. L'elenco del computer resta uguale alla stable.
        Check ($snap['sel_post'] -eq $snap['sel_category'] -and $snap['sel_post'].Split("`n")[0] -eq ([string]$base.sel_post).Split("`n")[0]) 'LAB L06 elenchi dopo un postback uguali al GET (computer uguale alla stable)'
        Check ($snap['contacts_post'] -eq $snap['contacts_get'] -and $snap['contacts_post'] -eq $base.contacts_post -and $snap['contacts_get'].Contains('href=')) 'LAB L09 telefono, promozione ed e-mail dopo un postback uguali al GET e alla stable'
        Check ($snap['fb_post'] -like '*non sono stati aggiunti*') ("LAB L06b il postback e un rifiuto '" + $snap['fb_post'] + "'")
        $want = $snap['search_expect'] + $(if ($snap['search_expect'].Contains('?')) { '&' } else { '?' }) + 'q=cavo'
        Check ($snap['search_url'] -eq $want -and $snap['search_url'] -eq $base.search_url) ("LAB L07 ricerca di riserva con ambito '" + $snap['search_url'] + "' (stable '" + $base.search_url + "')")
        Check ($snap['search_all_url'] -eq 'articoli.aspx?q=cavo' -and $snap['search_all_url'] -eq $base.search_all_url) ("LAB L07b ricerca di riserva con Tutti i settori '" + $snap['search_all_url'] + "'")
        Check ($snap['mobile_url'] -eq $base.mobile_url) ("LAB L08 ricerca del telefono con ambito '" + $snap['mobile_url'] + "'")
    }
}

if ($script:failures -gt 0) { Write-Output ("FAILURES=" + $script:failures); exit 1 }
Write-Output 'ALL PASS'
