[CmdletBinding()]
param([switch]$SkipMutants)

# GCR-BADGE-1A - widget del negozio di Google (ex badge Recensioni dei clienti) sulle pagine pubbliche, spento di default.
# (A) prova unitaria: App_Code\KeepStoreContentSecurityPolicy.vb + App_Code\KeepStoreGoogleStoreWidget.vb + Tools\GoogleStoreWidgetHarness.vb (compilati insieme).
# (B) controlli sul sorgente di Page.master(.vb), KeepStoreSecurity.vb, KeepStoreGoogleStoreWidgetData.vb. (C) mutanti su A e B: ognuno deve far fallire il collaudo.
# Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n") }

$cspSrc = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'
$wSrc = Read-Repo 'App_Code\KeepStoreGoogleStoreWidget.vb'
$dataSrc = Read-Repo 'App_Code\KeepStoreGoogleStoreWidgetData.vb'
$secSrc = Read-Repo 'App_Code\KeepStoreSecurity.vb'
$mvb = Read-Repo 'Page.master.vb'
$mas = Read-Repo 'Page.master'
$tenantSrc = Read-Repo 'App_Code\StorefrontSeoTenantContext.vb'
$policySrc = Read-Repo 'App_Code\StorefrontCanonicalHostPolicy.vb'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsWidget-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

function Run-Unit([string]$csp, [string]$w) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreContentSecurityPolicy.vb'; $b = Join-Path $dir 'KeepStoreGoogleStoreWidget.vb'
    [IO.File]::WriteAllText($a, $csp, $utf8); [IO.File]::WriteAllText($b, $w, $utf8)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Web.dll /reference:System.Configuration.dll $a $b (Join-Path $PSScriptRoot 'GoogleStoreWidgetHarness.vb') 2>&1
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Fails = @(); Text = ($out -join "`n") } }
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    $fails = @($lines | Where-Object { $_ -like 'FAIL *' })
    return [pscustomobject]@{ Compiled = $true; Fails = $fails; Code = $code; Lines = $lines }
}

function Get-Body([string]$text, [string]$startPattern) {
    $m = [regex]::Match($text, $startPattern)
    if (-not $m.Success) { return '' }
    $rest = $text.Substring($m.Index)
    $e = [regex]::Match($rest, '\n    End (Sub|Function)')
    if (-not $e.Success) { return $rest }
    return $rest.Substring(0, $e.Index)
}

# --- (B) controlli sul sorgente: restituisce l'elenco dei fallimenti ---
function Get-SourceFailures([string]$csp, [string]$w, [string]$data, [string]$sec, [string]$mvb, [string]$mas, [string]$tenant, [string]$policy) {
    $f = New-Object System.Collections.Generic.List[string]
    if ($mvb -notmatch 'Protected Overrides Sub Render\(ByVal writer As System\.Web\.UI\.HtmlTextWriter\)[\s\S]{0,300}PrepareThirdPartyScripts\(\)[\s\S]{0,120}MyBase\.Render\(writer\)') { $f.Add('S1 i terzi si decidono nel Render del master, subito prima di MyBase.Render') }
    $prep = Get-Body $mvb 'Private Function GoogleStoreWidgetScript\(\) As String'
    $gates = @('If Not KeepStoreGoogleStoreWidget.IsEnabled() Then Return String.Empty', 'If Not IsFinalGetResponse() Then Return String.Empty', 'If Not KeepStoreGoogleStoreWidget.IsAllowedPage(Me.Page.AppRelativeVirtualPath) Then Return String.Empty',
               'If Context.Session Is Nothing Then Return String.Empty', 'If CurrentLoginIdSafe() > 0 Then Return String.Empty', 'If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty',
               'KeepStoreGoogleStoreWidgetData.MerchantIdForCompany(', 'If merchantId.Length = 0 Then Return String.Empty', 'KeepStoreGoogleStoreWidget.BuildScript(', 'KeepStoreGoogleStoreWidget.PositionFor(')
    $final = Get-Body $mvb 'Private Function IsFinalGetResponse\(\) As Boolean'
    if ($final -notmatch 'If Not String\.Equals\(Request\.HttpMethod, "GET", StringComparison\.OrdinalIgnoreCase\) Then Return False') { $f.Add('S2a solo GET') }
    if ($final -notmatch '\(Response\.StatusCode = 200\) AndAlso Not Response\.IsRequestBeingRedirected AndAlso String\.IsNullOrEmpty\(Response\.RedirectLocation\) AndAlso\s+Not Response\.SuppressContent AndAlso Not IsLoginPostRejected\(Context\)') { $f.Add('S2b la risposta deve essere finale: 200, non rediretta, senza indirizzo di redirect, non soppressa, login non rifiutato (tutte insieme)') }
    foreach ($g in $gates) { if (-not $prep.Contains($g)) { $f.Add('S2 GoogleStoreWidgetScript deve contenere: ' + $g) } }
    $third = Get-Body $mvb 'Private Sub PrepareThirdPartyScripts\(\)'
    if ($third -notmatch 'litGoogleStoreWidget\.Text = String\.Empty[\s\S]*Dim widgetScript As String = GoogleStoreWidgetScript\(\)') { $f.Add('S3 il segnaposto si azzera prima di ogni decisione') }
    if ($third -notmatch 'If flags <> 0 AndAlso Not KeepStoreSecurity\.AllowThirdParty\(Response, flags Or surveyBit\) Then Return[\s\S]{0,200}litGoogleStoreWidget\.Text = widgetScript') { $f.Add('S4 prima la CSP, poi il Literal; se la CSP non si imposta niente snippet') }
    if ($mas -notmatch '<asp:Literal ID="litGoogleStoreWidget" runat="server" EnableViewState="False" />') { $f.Add('S5 il segnaposto e un Literal senza ViewState') }
    if ($mas -notmatch '(?s)<head runat="server">.*<asp:Literal ID="litGoogleStoreWidget".*</head>') { $f.Add('S6 il Literal sta nella head') }
    if ($mvb -match '(?i)Header\.Controls\.Add[^
]*(Widget|Merchant)') { $f.Add('S7 niente Header.Controls.Add (la head contiene blocchi server)') }
    $allow = Get-Body $sec 'Public Function AllowThirdParty\(resp As HttpResponse, flags As Integer\) As Boolean'
    if ($allow -notmatch 'resp\.Headers\("Content-Security-Policy"\)' -or $allow -notmatch 'KeepStoreContentSecurityPolicy\.Compose\(flags\)' -or $allow -notmatch 'SafeSetHeader\(resp, "Content-Security-Policy", wanted\)' -or $allow -notmatch 'GetValues\("Content-Security-Policy"\)' -or $allow -notmatch '\.Length = 1') { $f.Add('S8 AllowThirdParty: solo se c e gia una CSP, la sostituisce con la composta e verifica che sia una sola') }
    if ($sec -match 'apis\.google\.com|gstatic|default-src') { $f.Add('S9 KeepStoreSecurity senza testi di policy ne host Google') }
    if ($data -notmatch 'ConfiguredDatabaseScopeKey\(\)' -or $data -notmatch 'AddMinutes\(10\)' -or $data -notmatch 'AddSeconds\(60\)' -or $data -notmatch 'KeepStoreGoogleStoreWidget\.PickMerchantIds\(') { $f.Add('S10 ID Merchant: cache per database e azienda, 10 minuti, 60 secondi se errore, scelta senza ambiguita') }
    if ($data -notmatch 'Dim key As String = CachePrefix & scope') { $f.Add('S10b la chiave della cache include il database configurato') }
    if ($data -notmatch 'Dim key As String = CachePrefix & scope') { $f.Add('S10b la chiave della cache include il database configurato') }
    if ($data -notmatch 'Dim key As String = CachePrefix & scope') { $f.Add('S10b la chiave della cache include il database configurato') }
    if ($data -notmatch '(?s)Catch.*AddSeconds\(60\)') { $f.Add('S11 una lettura fallita non resta in cache a lungo') }
    if ($tenant -match 'google_merchant_id' -or $policy -match 'google_merchant_id') { $f.Add('S12 l ID Merchant non entra nella query principale delle aziende') }
    if (($w + $csp + $sec + $data) -match '(?i)taikun|webaffare|onsus') { $f.Add('S13 nessun cliente nel codice condiviso') }
    if ($w -notmatch '"~/default\.aspx", "~/articoli\.aspx"') { $f.Add('S14 elenco pagine: HOME e catalogo') }
    return $f
}

try {
    Write-Host '(A) prova unitaria'
    $r = Run-Unit $cspSrc $wSrc
    if (-not $r.Compiled) { Add-Failure ('A0 il codice compila con il collaudo: ' + $r.Text) }
    elseif ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) } }
    else { Write-Host ('  ok   A1 casi unitari: ' + (@($r.Lines | Where-Object { $_ -like 'ok *' }).Count)) }

    Write-Host '(B) sorgente'
    $sf = @(Get-SourceFailures $cspSrc $wSrc $dataSrc $secSrc $mvb $mas $tenantSrc $policySrc)
    foreach ($x in $sf) { Add-Failure $x }
    if ($sf.Count -eq 0) { Write-Host '  ok   B controlli sul sorgente' }
    $callers = @(Get-ChildItem -LiteralPath $repo -Recurse -Include *.vb -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\(\.claude|\.ai-review|Tools|\.git)\\' } | Where-Object { ([IO.File]::ReadAllText($_.FullName, $utf8)) -match 'AllowThirdParty' } | ForEach-Object { $_.Name })
    $expectedCallers = @('KeepStoreSecurity.vb', 'Page.master.vb')
    if ($callers.Count -ne 2 -or @($callers | Where-Object { $expectedCallers -notcontains $_ }).Count -ne 0) { Add-Failure ('B20 chi imposta la CSP del widget: ' + ($callers -join ',')) } else { Write-Host '  ok   B20 la CSP del widget si imposta solo da Page.master' }

    # (C) mutanti
    $mutants = @(
        @('interruttore-sempre-acceso', 'w', 'Return text IsNot Nothing AndAlso String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)', 'Return True'),
        @('interruttore-senza-trim', 'w', 'String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)', 'String.Equals(text, "true", StringComparison.OrdinalIgnoreCase)'),
        @('pagina-scheda-prodotto-ammessa', 'w', '{"~/default.aspx", "~/articoli.aspx"}', '{"~/default.aspx", "~/articoli.aspx", "~/articolo.aspx"}'),
        @('pagina-con-prefisso', 'w', 'If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True', 'If appRelativeVirtualPath.StartsWith(page, StringComparison.OrdinalIgnoreCase) Then Return True'),
        @('pagina-solo-minuscole', 'w', 'If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True', 'If String.Equals(appRelativeVirtualPath, page, StringComparison.Ordinal) Then Return True'),
        @('id-con-zero-iniziale', 'w', '^[1-9][0-9]{0,15}\z', '^[0-9]{1,16}\z'),
        @('massimo-oltre-2-alla-53', 'w', 'MaxMerchantId As Long = 9007199254740991L', 'MaxMerchantId As Long = 9007199254740993L'),
        @('id-senza-limite-superiore', 'w', 'If value < 1L OrElse value > MaxMerchantId Then Return String.Empty', 'If value < 1L Then Return String.Empty'),
        @('elenco-con-id-su-piu-righe', 'w', ' OrElse counts(row.Key) <> 1', ''),
        @('elenco-senza-trim', 'w', 'ParseMerchantId(If(row.Value, String.Empty).Trim())', 'ParseMerchantId(If(row.Value, String.Empty))'),
        @('elenco-id-non-positivi', 'w', 'If row.Key <= 0 OrElse', 'If'),
        @('posizione-sempre-a-sinistra', 'w', 'Return If(whatsAppOnLeft, "RIGHT_BOTTOM", "LEFT_BOTTOM")', 'Return "LEFT_BOTTOM"'),
        @('snippet-id-tra-virgolette', 'w', 'merchant_id: " & merchantId & ",', 'merchant_id: ''" & merchantId & "'','),
        @('snippet-senza-listener', 'w', 'merchantWidgetScript.addEventListener(''load'', function () {', '(function () {'),
        @('snippet-posizione-libera', 'w', 'If position <> "LEFT_BOTTOM" AndAlso position <> "RIGHT_BOTTOM" Then Return String.Empty', ''),
        @('snippet-id-vuoto', 'w', 'String.IsNullOrEmpty(merchantId) OrElse ParseMerchantId(merchantId) <> merchantId', 'ParseMerchantId(merchantId) <> merchantId'),
        @('snippet-id-non-canonico', 'w', ' OrElse ParseMerchantId(merchantId) <> merchantId', ''),
        @('host-script-sbagliato', 'csp', 'GoogleStoreWidgetScriptHost As String = "https://www.gstatic.com"', 'GoogleStoreWidgetScriptHost As String = "https://apis.google.com"'),
        @('script-src-senza-fonti-di-default', 'csp', '" script-src " & DefaultSources & " " & String.Join(" ", scripts.ToArray()) & ";"', '" script-src ''self'' " & String.Join(" ", scripts.ToArray()) & ";"'),
        @('frame-src-senza-blob-e-data', 'csp', '" frame-src " & FrameSources & " " & GoogleFrameHost & ";"', '" frame-src ''self'' " & GoogleFrameHost & ";"'),
        @('csp-senza-controllo-di-una-esistente', 'sec', 'If String.IsNullOrEmpty(resp.Headers("Content-Security-Policy")) Then Return False', ''),
        @('csp-senza-controllo-di-una-sola', 'sec', 'Return values IsNot Nothing AndAlso values.Length = 1 AndAlso values(0) = wanted', 'Return True'),
        @('cache-senza-database', 'data', 'Dim key As String = CachePrefix & scope', 'Dim key As String = CachePrefix'),
        @('errore-in-cache-per-10-minuti', 'data', 'DateTime.UtcNow.AddSeconds(60)', 'DateTime.UtcNow.AddMinutes(10)'),
        @('render-senza-i-terzi', 'mvb', ('        PrepareThirdPartyScripts()'+[char]10+'        MyBase.Render(writer)'), '        MyBase.Render(writer)'),
        @('interruttore-ignorato', 'mvb', 'If Not KeepStoreGoogleStoreWidget.IsEnabled() Then Return String.Empty', ''),
        @('anche-con-post', 'mvb', 'If Not String.Equals(Request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) Then Return False', ''),
        @('stato-diverso-da-200', 'mvb', '(Response.StatusCode = 200) AndAlso ', ''),
        @('durante-una-redirect', 'mvb', 'Not Response.IsRequestBeingRedirected AndAlso ', ''),
        @('con-indirizzo-di-redirect', 'mvb', 'String.IsNullOrEmpty(Response.RedirectLocation) AndAlso', 'True AndAlso'),
        @('risposta-soppressa', 'mvb', 'Not Response.SuppressContent AndAlso ', ''),
        @('pagina-qualunque', 'mvb', 'If Not KeepStoreGoogleStoreWidget.IsAllowedPage(Me.Page.AppRelativeVirtualPath) Then Return String.Empty', ''),
        @('anche-per-chi-ha-fatto-accesso', 'mvb', 'If CurrentLoginIdSafe() > 0 Then Return String.Empty', ''),
        @('senza-id-merchant', 'mvb', 'If merchantId.Length = 0 Then Return String.Empty', ''),
        @('csp-dopo-lo-snippet', 'mvb', ('            If flags <> 0 AndAlso Not KeepStoreSecurity.AllowThirdParty(Response, flags Or surveyBit) Then Return'+[char]10+'            litGoogleStoreWidget.Text = widgetScript'), ('            litGoogleStoreWidget.Text = widgetScript'+[char]10+'            If flags <> 0 AndAlso Not KeepStoreSecurity.AllowThirdParty(Response, flags Or surveyBit) Then Return')),
        @('csp-non-controllata', 'mvb', 'If flags <> 0 AndAlso Not KeepStoreSecurity.AllowThirdParty(Response, flags Or surveyBit) Then Return', 'If flags <> 0 Then KeepStoreSecurity.AllowThirdParty(Response, flags Or surveyBit)'),
        @('segnaposto-non-azzerato', 'mvb', ('        litGoogleStoreWidget.Text = String.Empty'+[char]10+'        litMetaPixel.Text = String.Empty'), '        litMetaPixel.Text = String.Empty'),
        @('posizione-fissa-a-destra', 'mvb', 'KeepStoreGoogleStoreWidget.PositionFor(whatsAppOnLeft)', '"RIGHT_BOTTOM"'),
        @('anonimo-invertito', 'mvb', 'If CurrentLoginIdSafe() > 0 Then Return String.Empty', 'If Not CurrentLoginIdSafe() > 0 Then Return String.Empty'),
        @('interruttore-invertito', 'mvb', 'If Not KeepStoreGoogleStoreWidget.IsEnabled() Then Return String.Empty', 'If KeepStoreGoogleStoreWidget.IsEnabled() Then Return String.Empty'),
        @('pagina-invertita', 'mvb', 'If Not KeepStoreGoogleStoreWidget.IsAllowedPage(Me.Page.AppRelativeVirtualPath) Then Return String.Empty', 'If KeepStoreGoogleStoreWidget.IsAllowedPage(Me.Page.AppRelativeVirtualPath) Then Return String.Empty'),
        @('risposta-finale-in-or', 'mvb', '(Response.StatusCode = 200) AndAlso Not Response.IsRequestBeingRedirected', '(Response.StatusCode = 200) OrElse Not Response.IsRequestBeingRedirected'),
        @('sessione-assente-ammessa', 'mvb', 'If Context.Session Is Nothing Then Return String.Empty', ''),
        @('segnaposto-con-viewstate', 'mas', '<asp:Literal ID="litGoogleStoreWidget" runat="server" EnableViewState="False" />', '<asp:Literal ID="litGoogleStoreWidget" runat="server" />')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(C) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $name = $m[0]; $file = $m[1]; $find = $m[2]; $rep = $m[3]
            $src = @{ csp = $cspSrc; w = $wSrc; data = $dataSrc; sec = $secSrc; mvb = $mvb; mas = $mas }
            if (-not $src[$file].Contains($find)) { Add-Failure ('mutante ' + $name + ': testo da mutare non trovato'); continue }
            $src[$file] = $src[$file].Replace($find, $rep)
            $dead = $false
            if ($file -eq 'csp' -or $file -eq 'w') {
                $mr = Run-Unit $src['csp'] $src['w']
                if (-not $mr.Compiled) { Add-Failure ('mutante ' + $name + ' non compila (uccisione falsa)'); continue }
                if ($mr.Fails.Count -gt 0 -or $mr.Code -ne 0) { $dead = $true }
            }
            if (-not $dead) {
                $sf2 = @(Get-SourceFailures $src['csp'] $src['w'] $src['data'] $src['sec'] $src['mvb'] $src['mas'] $tenantSrc $policySrc)
                if ($sf2.Count -gt 0) { $dead = $true }
            }
            if ($dead) { $killed++; Write-Host ('  ok   mutante ' + $name + ' ucciso') } else { Add-Failure ('mutante ' + $name + ' SOPRAVVISSUTO') }
        }
        Write-Host ('  mutanti uccisi ' + $killed + '/' + $mutants.Count)
    }
}
finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($failures.Count -gt 0) { Write-Host ('GOOGLE_STORE_WIDGET FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'GOOGLE_STORE_WIDGET PASS'
