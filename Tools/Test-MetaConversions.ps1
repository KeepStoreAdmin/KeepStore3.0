[CmdletBinding()]
param([switch]$SkipMutants)

# META-CAPI-1B - Conversions API di Meta lato sito (Purchase dal server, stesso event_id del browser), spenta di default.
# (A) prova unitaria: nucleo DPAPI + KeepStoreContentSecurityPolicy.vb + KeepStoreConsent.vb + KeepStoreMetaPixel.vb + KeepStoreMetaConversions.vb + Tools\MetaConversionsHarness.vb.
# (B) controlli sul sorgente: aggancio nel master DOPO il Try del browser, condizioni dell'invio, nessun X-Forwarded-For, registro senza dati, trasporto. (C) mutanti su A e B.
# Nessuna rete, nessun database. DPAPI vero in una cartella temporanea. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n") }

$src = @{
    core = Read-Repo 'App_Code\KeepStoreDpapiSecretDeposit.vb'
    csp = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'
    con = Read-Repo 'App_Code\KeepStoreConsent.vb'
    px = Read-Repo 'App_Code\KeepStoreMetaPixel.vb'
    capi = Read-Repo 'App_Code\KeepStoreMetaConversions.vb'
    snd = Read-Repo 'App_Code\KeepStoreMetaConversionsSender.vb'
    mvb = Read-Repo 'Page.master.vb'
}
$unitKeys = @('core', 'csp', 'con', 'px', 'capi')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsMetaCapi-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

function Run-Unit($set) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    $files = @()
    foreach ($k in $unitKeys) { $f = Join-Path $dir ($k + '.vb'); [IO.File]::WriteAllText($f, $set[$k], $utf8); $files += $f }
    $exe = Join-Path $dir 'h.exe'
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Web.dll /reference:System.Configuration.dll /reference:System.Security.dll $files (Join-Path $PSScriptRoot 'MetaConversionsHarness.vb') 2>&1
        if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Fails = @(); Code = 1; Text = ($out -join "`n") } }
        $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $prev }
    $fails = @($lines | Where-Object { $_ -like 'FAIL *' })
    return [pscustomobject]@{ Compiled = $true; Fails = $fails; Code = $code; Lines = $lines }
}

function Count-Of([string]$text, [string]$needle) {
    $n = 0; $i = 0
    while (($i = $text.IndexOf($needle, $i, [StringComparison]::Ordinal)) -ge 0) { $n++; $i += $needle.Length }
    return $n
}

function Get-Body([string]$text, [string]$startPattern) {
    $m = [regex]::Match($text, $startPattern)
    if (-not $m.Success) { return '' }
    $end = $text.IndexOf("`n    End Sub", $m.Index)
    if ($end -lt 0) { return '' }
    return $text.Substring($m.Index, $end - $m.Index)
}

function Get-SourceFailures($s) {
    $f = New-Object System.Collections.Generic.List[string]
    $nl = [char]10
    # Master: il Purchase per il server si sceglie con la STESSA condizione del marcatore, subito dopo, e si invia dopo l'End Try del browser, dentro un Try proprio.
    $body = Get-Body $s['mvb'] 'Private Sub PrepareThirdPartyScripts\(\)'
    if ($body.Length -eq 0) { $f.Add('master: PrepareThirdPartyScripts non trovata') }
    else {
        $clear = '            If purchase IsNot Nothing AndAlso pixelScript.Length > 0 Then KeepStoreMetaPixelPurchase.ClearPending(Context.Session, purchase.CompanyId, purchase.UtentiId, purchase.DocumentId)'
        $pick = $clear + $nl + '            If purchase IsNot Nothing AndAlso pixelScript.Length > 0 Then' + $nl + '                capiPurchase = purchase' + $nl + '                capiPixel = pixelId' + $nl + '                capiPath = path' + $nl + '            End If'
        if (-not $body.Contains($pick)) { $f.Add('master: scelta del Purchase per il server non subito dopo ClearPending con la stessa condizione') }
        $tail = '            litGoogleSurvey.Text = String.Empty' + $nl + '            Context.Items.Remove(KeepStoreConsent.ManageHrefItemKey)' + $nl + '        End Try' + $nl + '        If capiPurchase IsNot Nothing Then' + $nl + '            Try' + $nl + '                KeepStoreMetaConversionsSender.TrySendPurchase(Context, capiPath, capiPixel, capiPurchase)' + $nl + '            Catch' + $nl + '            End Try' + $nl + '        End If'
        if (-not $body.EndsWith($tail)) { $f.Add('master: invio non dopo l''End Try del browser o senza Try proprio') }
        $tryAt = $body.IndexOf($nl + '        Try' + $nl)
        $declAt = $body.IndexOf('        Dim capiPurchase As KeepStoreMetaPixel.PurchaseData = Nothing')
        if ($declAt -lt 0 -or $tryAt -lt 0 -or $declAt -gt $tryAt) { $f.Add('master: variabili del Purchase per il server non dichiarate prima del Try') }
    }
    if ((Count-Of $s['mvb'] 'KeepStoreMetaConversionsSender.') -ne 1) { $f.Add('master: un solo punto di invio') }
    if ((Count-Of $s['mvb'] 'KeepStoreMetaPixelPurchase.ClearPending(') -ne 1) { $f.Add('master: un solo ClearPending del Purchase') }

    # Orchestratore: condizioni, mai eccezioni, nessun X-Forwarded-For, registro solo con codici.
    $snd = $s['snd']
    $tsp = Get-Body $snd 'Public Shared Sub TrySendPurchase\('
    if (-not $tsp.Contains("ByVal purchase As KeepStoreMetaPixel.PurchaseData)$nl        Try$nl")) { $f.Add('invio: il corpo non inizia con Try') }
    if (-not $tsp.Contains($nl + '        Catch' + $nl + '            Try' + $nl + '                If purchase IsNot Nothing Then WriteOutcome("PREPARE_FAILED"') -or -not $tsp.EndsWith($nl + '        End Try')) { $f.Add('invio: il corpo non finisce con un Catch generale') }
    foreach ($need in @(
        'If Not KeepStoreMetaConversions.IsEnabled() Then Return',
        'If context.Items(SentItemKey) IsNot Nothing Then Return',
        'If Not KeepStoreMetaPixel.IsPurchasePage(pageVirtualPath) Then Return',
        'If KeepStoreConsent.ReadState(request, KeepStoreConsent.ScopeMeta) <> KeepStoreConsent.ConsentState.Accepted Then Return',
        'If Not KeepStoreMetaConversions.IsConsentRecentEnough(consentEpoch, since) Then Return',
        'If tenant Is Nothing OrElse tenant.CompanyId <= 0 OrElse tenant.CompanyId <> purchase.CompanyId Then Return',
        'KeepStoreMetaConversions.PublicClientIp(request.UserHostAddress)',
        'context.Items(SentItemKey) = True')) {
        if (-not $tsp.Contains($need)) { $f.Add('invio: manca ' + $need) }
    }
    foreach ($k in @('snd', 'capi')) {
        if ($s[$k] -match '(?i)x-forwarded-for|ServerVariables|X-Real-IP') { $f.Add($k + ': letto un indirizzo da intestazioni del client') }
    }
    if ((Count-Of $snd 'KeepStoreLog.') -ne 1) { $f.Add('invio: il registro si scrive solo da WriteOutcome') }
    if ($s['capi'].Contains('KeepStoreLog.')) { $f.Add('modulo: nessun registro nelle parti pure') }
    $wo = Get-Body $snd 'Private Shared Sub WriteOutcome\('
    if (-not $wo.Contains('KeepStoreLog.Info(LogArea, "Purchase " & outcome & " documento=" & documentId.ToString(CultureInfo.InvariantCulture) & " azienda=" & companyId.ToString(CultureInfo.InvariantCulture))')) { $f.Add('invio: riga del registro diversa da codice, documento e azienda') }
    if ($s['capi'].Contains('ProtectedData') -or $snd.Contains('ProtectedData')) { $f.Add('DPAPI fuori dal nucleo') }

    # Trasporto: TLS aggiunto e mai tolto, tempi brevi, niente redirect, risposta letta al massimo 4 KB.
    foreach ($need in @(
        'ServicePointManager.SecurityProtocol = ServicePointManager.SecurityProtocol Or CType(3072, SecurityProtocolType)',
        'request.Timeout = 5000', 'request.ReadWriteTimeout = 5000', 'request.AllowAutoRedirect = False', 'request.ServicePoint.Expect100Continue = False',
        'request.ContentType = "application/x-www-form-urlencoded"', 'While total < 4096')) {
        if (-not $s['capi'].Contains($need)) { $f.Add('trasporto: manca ' + $need) }
    }
    $eu = Get-Body ($s['capi'].Replace('    End Function', '    End Sub')) 'Public Shared Function EventsUrl\('
    if ($eu.Contains('token')) { $f.Add('indirizzo: il token non entra mai nell''URL') }
    return $f
}

try {
    Write-Host '(A) prova unitaria'
    $r = Run-Unit $src
    if (-not $r.Compiled) { Add-Failure ('la prova non compila: ' + $r.Text) }
    else {
        foreach ($l in $r.Lines) { Write-Host ('  ' + $l) }
        if ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { Add-Failure ('prova unitaria: ' + $r.Fails.Count + ' fallimenti') }
    }
    Write-Host '(B) sorgente'
    foreach ($x in @(Get-SourceFailures $src)) { Add-Failure $x }
    if ($failures.Count -eq 0) { Write-Host '  ok   sorgente' }

    $mutants = @(
        @('ip-privato-tenuto', 'capi', '            If b(0) = 192 AndAlso b(1) = 168 Then Return String.Empty', ''),
        @('ip-cgnat-tenuto', 'capi', '            If b(0) = 100 AndAlso b(1) >= 64 AndAlso b(1) <= 127 Then Return String.Empty', ''),
        @('token-non-codificato', 'capi', ('"&access' + '_token=" & HttpUtility.UrlEncode(token)'), ('"&access' + '_token=" & token')),
        @('contesto-senza-pixel', 'capi', 'Return databaseIdentity & "|" & companyId.ToString(CultureInfo.InvariantCulture) & "|" & pixelId', 'Return databaseIdentity & "|" & companyId.ToString(CultureInfo.InvariantCulture)'),
        @('radice-nella-webroot-ammessa', 'capi', '            If Not IsRootOutsideWebApplication(root, webRoot) Then Return MetaCapiTokenState.Unavailable', ''),
        @('token-corto-ammesso', 'capi', '"^[\x21-\x7E]{20,1024}\z"', '"^[\x21-\x7E]{1,1024}\z"'),
        @('nuovo-tentativo', 'capi', '            Catch' + [char]10 + '                Return "SEND_FAILED"', '            Catch' + [char]10 + '                Try' + [char]10 + '                    status = transport.Post(url, body)' + [char]10 + '                Catch' + [char]10 + '                End Try' + [char]10 + '                Return "SEND_FAILED"'),
        @('valore-diverso-dal-browser', 'capi', '"value"":").Append(valueText)', '"value"":").Append(total.ToString(inv))'),
        @('evento-senza-user-agent', 'capi', 'eventTime <= 0L OrElse String.IsNullOrEmpty(userAgent) OrElse', 'eventTime <= 0L OrElse'),
        @('indirizzo-con-query', 'capi', 'url.Contains("?") OrElse ', ''),
        @('data-minima-ignorata', 'capi', '        Return consentEpoch >= sinceEpoch', '        Return True'),
        @('user-agent-non-troncato', 'capi', '        If t.Length > MaxUserAgent Then t = t.Substring(0, MaxUserAgent)', ''),
        @('fbc-non-validato', 'capi', 'If raw Is Nothing OrElse raw.Length > 530 OrElse Not FbcRegex.IsMatch(raw) Then Return String.Empty', 'If raw Is Nothing Then Return String.Empty'),
        @('epoca-del-consenso-sbagliata', 'con', '        Return epoch' + [char]10 + '    End Function', '        Return epoch + 1L' + [char]10 + '    End Function'),
        @('browser-valore-non-arrotondato', 'px', 'Dim rounded As Decimal = Math.Round(total, 2, MidpointRounding.AwayFromZero)', 'Dim rounded As Decimal = Math.Round(total, 2)'),
        @('invio-dentro-il-try', 'mvb', '                capiPurchase = purchase', '                KeepStoreMetaConversionsSender.TrySendPurchase(Context, path, pixelId, purchase)'),
        @('invio-senza-try-proprio', 'mvb', '            Try' + [char]10 + '                KeepStoreMetaConversionsSender.TrySendPurchase(Context, capiPath, capiPixel, capiPurchase)' + [char]10 + '            Catch' + [char]10 + '            End Try', '            KeepStoreMetaConversionsSender.TrySendPurchase(Context, capiPath, capiPixel, capiPurchase)'),
        @('invio-senza-snippet', 'mvb', '            If purchase IsNot Nothing AndAlso pixelScript.Length > 0 Then' + [char]10 + '                capiPurchase', '            If purchase IsNot Nothing Then' + [char]10 + '                capiPurchase'),
        @('senza-interruttore', 'snd', '            If Not KeepStoreMetaConversions.IsEnabled() Then Return' + [char]10, ''),
        @('due-volte-per-richiesta', 'snd', '            If context.Items(SentItemKey) IsNot Nothing Then Return' + [char]10, ''),
        @('senza-consenso', 'snd', '            If KeepStoreConsent.ReadState(request, KeepStoreConsent.ScopeMeta) <> KeepStoreConsent.ConsentState.Accepted Then Return' + [char]10, ''),
        @('azienda-diversa', 'snd', ' OrElse tenant.CompanyId <> purchase.CompanyId Then Return', ' Then Return'),
        @('ip-da-x-forwarded-for', 'snd', 'request.UserHostAddress', 'request.Headers("X-Forwarded-For")'),
        @('registro-con-user-agent', 'snd', '                WriteOutcome("PAYLOAD_SKIPPED", purchase.DocumentId, purchase.CompanyId)', '                KeepStoreLog.Info(LogArea, userAgent)'),
        @('invio-che-lancia', 'snd', '        Catch' + [char]10 + '            Try' + [char]10 + '                If purchase IsNot Nothing Then WriteOutcome("PREPARE_FAILED"', '        Catch ex As ArgumentException' + [char]10 + '            Try' + [char]10 + '                If purchase IsNot Nothing Then WriteOutcome("PREPARE_FAILED"'),
        @('tls-sovrascritto', 'capi', 'ServicePointManager.SecurityProtocol = ServicePointManager.SecurityProtocol Or CType(3072, SecurityProtocolType)', 'ServicePointManager.SecurityProtocol = CType(3072, SecurityProtocolType)'),
        @('redirect-seguito', 'capi', 'request.AllowAutoRedirect = False', 'request.AllowAutoRedirect = True'),
        @('timeout-lungo', 'capi', 'request.Timeout = 5000', 'request.Timeout = 100000')
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(C) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $name = $m[0]; $file = $m[1]; $find = $m[2]; $rep = $m[3]
            $cur = @{}; foreach ($k in $src.Keys) { $cur[$k] = $src[$k] }
            if (-not $cur[$file].Contains($find)) { Add-Failure ('mutante ' + $name + ': testo da mutare non trovato'); continue }
            $cur[$file] = $cur[$file].Replace($find, $rep)
            $dead = $false
            if ($unitKeys -contains $file) {
                $mr = Run-Unit $cur
                if (-not $mr.Compiled) { Add-Failure ('mutante ' + $name + ' non compila (uccisione falsa)'); continue }
                if ($mr.Fails.Count -gt 0 -or $mr.Code -ne 0) { $dead = $true }
            }
            if (-not $dead) {
                $sf2 = @(Get-SourceFailures $cur)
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

if ($failures.Count -gt 0) { Write-Host ('META_CAPI FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'META_CAPI PASS'
