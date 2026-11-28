[CmdletBinding()]
param([switch]$SkipMutants)

# GCR-OPTIN-1A, META-PIXEL-1D - attivazione di Recensioni dei clienti su Google (opt-in) sulla conferma ordine: le pagine caricano e depositano i dati, il solo Page.master
# li emette (consenso, CSP, risposta finale) e consuma il marcatore.
# (A) prova unitaria: App_Code\KeepStoreContentSecurityPolicy.vb + App_Code\KeepStoreGoogleCustomerReviews.vb + Tools\GoogleCustomerReviewsHarness.vb (compilati insieme).
# (B) controlli sul sorgente di ordine.aspx(.vb), documentidettaglio.aspx.vb, KeepStoreSecurity.vb. (C) mutanti su A e B: ognuno deve far fallire il collaudo.
# Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$mysql = Join-Path $repo 'Bin\MySql.Data.dll'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n") }

$cspSrc = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'
$gcrSrc = Read-Repo 'App_Code\KeepStoreGoogleCustomerReviews.vb'
$secSrc = Read-Repo 'App_Code\KeepStoreSecurity.vb'
$ordVb = Read-Repo 'ordine.aspx.vb'
$ordAspx = Read-Repo 'ordine.aspx'
$detVb = Read-Repo 'documentidettaglio.aspx.vb'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsGcr-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

function Run-Unit([string]$csp, [string]$gcr) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreContentSecurityPolicy.vb'; $b = Join-Path $dir 'KeepStoreGoogleCustomerReviews.vb'
    [IO.File]::WriteAllText($a, $csp, $utf8); [IO.File]::WriteAllText($b, $gcr, $utf8)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Web.dll ('/reference:' + $mysql) $a $b (Join-Path $PSScriptRoot 'GoogleCustomerReviewsHarness.vb') 2>&1
    if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Compiled = $false; Fails = @(); Text = ($out -join "`n") } }
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $lines = @(& $exe 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
    $fails = @($lines | Where-Object { $_ -like 'FAIL *' })
    return [pscustomobject]@{ Compiled = $true; Fails = $fails; Code = $code; Lines = $lines }
}

# --- (B) controlli sul sorgente: restituisce l'elenco dei fallimenti ---
function Get-SourceFailures([string]$csp, [string]$gcr, [string]$sec, [string]$ord, [string]$aspx, [string]$det) {
    $f = New-Object System.Collections.Generic.List[string]
    if ($sec -notmatch 'KeepStoreContentSecurityPolicy\.Strict\(\)') { $f.Add('S1 AddSecurityHeaders usa la CSP stretta condivisa') }
    if ($sec -match 'AllowGoogleCustomerReviews|GoogleSurveyItemsKey|IsGoogleSurveyRequested') { $f.Add('S2 nessuna funzione della sicurezza allarga la CSP per il sondaggio: lo fa il master con la CSP composta') }
    if ($sec -match 'apis\.google\.com|default-src') { $f.Add('S3 KeepStoreSecurity non contiene testi di policy ne host Google') }
    if ($ord -notmatch 'commitCompleted = True[\s\S]{0,700}If TipoDoc = KeepStoreGoogleCustomerReviews\.OrderDocumentType Then[\s\S]{0,200}KeepStoreGoogleCustomerReviews\.MarkPending\(Me\.Session, orderIdentity\.CompanyId, orderIdentity\.UtentiId, id\)') { $f.Add('S4 il marcatore si scrive dopo il commit e solo per un ordine (tipo 4)') }
    if (-not $ord.Contains("If documentType = KeepStoreGoogleCustomerReviews.OrderDocumentType Then`n            KeepStoreGoogleCustomerReviews.TryDeposit(conn, HttpContext.Current, documentId, ownerUtentiId, identity.CompanyId)`n        End If")) { $f.Add('S5 la ricevuta deposita i dati solo per un ordine, con utente e azienda dell identita') }
    if (([regex]::Matches($ord, 'KeepStoreGoogleCustomerReviews\.MarkPending')).Count -ne 1) { $f.Add('S4b il marcatore si scrive in un solo punto, dopo il commit') }
    if (([regex]::Matches($ord, 'KeepStoreGoogleCustomerReviews\.TryDeposit\(')).Count -ne 1 -or $ord -match 'AllowGoogleCustomerReviews|litGoogleCustomerReviews|TryBuildForDocument|apis\.google\.com') { $f.Add('S6 ordine.aspx.vb deposita in un solo punto e non emette ne allarga la CSP') }
    if ($ord -match 'GCR_ShowOptIn_DocId' -or $det -match 'GCR_ShowOptIn_DocId') { $f.Add('S7 la chiave di sessione mai scritta non esiste piu') }
    if ($aspx -match 'litGoogleCustomerReviews') { $f.Add('S8 la ricevuta non ha piu il segnaposto del sondaggio (lo emette il master)') }
    if ($det -notmatch 'String\.Equals\(Convert\.ToString\(Request\.QueryString\("payreturn"\)\), "ok", StringComparison\.OrdinalIgnoreCase\)') { $f.Add('S9 documentidettaglio deposita solo con payreturn=ok') }
    if (([regex]::Matches($det, 'KeepStoreGoogleCustomerReviews\.TryDeposit\(c, HttpContext\.Current, idDocumento, _authorizedIdentity\.UtentiId, _authorizedIdentity\.CompanyId\)')).Count -ne 1) { $f.Add('S10 documentidettaglio deposita per il documento autorizzato, con utente e azienda dell identita, in un solo punto') }
    if ($det -match 'AllowGoogleCustomerReviews|litGoogleSurveyOptIn|apis\.google\.com|TryBuildForDocument') { $f.Add('S11 documentidettaglio non emette ne allarga la CSP: nessun host Google nella pagina') }
    $dgs = [regex]::Match($det, 'Private Sub TryDepositGoogleCustomerReviewsOptIn\([\s\S]*?\n    End Sub').Value
    if ($dgs -notmatch 'If idDocumento <> _authorizedDocumentId OrElse Not IsAuthorizedDocumentScopeCurrent\(\) Then Return') { $f.Add('S12 il deposito del dettaglio e riservato al documento autorizzato nello scope corrente') }
    if ($gcr -notmatch 'Dim key As String = PendingKey\([^\r\n]*\)[\s\S]{0,200}If Not IsPending\(session, companyId, utentiId, documentId\) Then Return Nothing') { $f.Add('S13 senza marcatore non si carica') }
    if ($gcr -notmatch 'd\.id=\?id AND d\.UtentiId=\?uid AND d\.AziendeId=\?aziendaId') { $f.Add('S14 il documento si legge per id, utente e azienda') }
    if ($gcr -notmatch 'If tipo <> OrderDocumentType Then Return Nothing') { $f.Add('S15 solo gli ordini (tipo 4)') }
    if (([regex]::Matches($gcr, 'ClearPending\(')).Count -ne 1 -or $gcr -notmatch 'Public Shared Sub ClearPending\(') { $f.Add('S16 la libreria non consuma mai il marcatore: la sola definizione di ClearPending, lo consuma il master') }
    if ($gcr -notmatch 'If script\.Length = 0 Then Return Nothing[\s\S]{0,100}Return New SurveyData\(documentId, companyId, utentiId, script\)') { $f.Add('S16b i dati escono solo con uno snippet costruito') }
    $dep = [regex]::Match($gcr, 'Public Shared Sub TryDeposit\([\s\S]*?\n    End Sub').Value
    foreach ($g in @('If context Is Nothing OrElse Not IsEnabled() Then Return', 'TryLoadForDocument(conn, context.Session, documentId, utentiId, companyId)', 'DepositSurvey(context.Items, data)', 'context.Response.Cache.SetCacheability(HttpCacheability.Private)', 'context.Response.Cache.SetNoStore()')) {
        if (-not $dep.Contains($g)) { $f.Add('S21 TryDeposit deve contenere: ' + $g) }
    }
    if ($gcr -match '"IT"' -or $gcr -match 'HtmlEncode') { $f.Add('S17 nessun paese inventato, nessun HtmlEncode dentro lo script') }
    if ($gcr -notmatch 'JavaScriptStringEncode') { $f.Add('S18 i valori si codificano per JavaScript') }
    if ($gcr -notmatch 'Try\s+documentDate = Convert\.ToDateTime\(rawDate, CultureInfo\.InvariantCulture\)\s+Catch\s+documentDate = DateTime\.Today\s+End Try') { $f.Add('S20 una data del documento non valida ripiega su oggi, non annulla lo snippet') }
    if (($gcr + $csp + $sec) -match '(?i)taikun|webaffare|onsus') { $f.Add('S19 nessun cliente nel codice condiviso') }
    return $f
}

try {
    Write-Host '(A) prova unitaria'
    $r = Run-Unit $cspSrc $gcrSrc
    if (-not $r.Compiled) { Add-Failure ('A0 il codice compila con il collaudo: ' + $r.Text) }
    elseif ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) } }
    else { Write-Host ('  ok   A1 casi unitari: ' + (@($r.Lines | Where-Object { $_ -like 'ok *' }).Count)) }

    Write-Host '(B) sorgente'
    $sf = @(Get-SourceFailures $cspSrc $gcrSrc $secSrc $ordVb $ordAspx $detVb)
    foreach ($x in $sf) { Add-Failure $x }
    if ($sf.Count -eq 0) { Write-Host '  ok   B controlli sul sorgente' }
    # nessuno in tutto il repository allarga la CSP da una pagina; il marcatore del sondaggio lo consuma e i dati li legge il solo master
    $files = @(Get-ChildItem -LiteralPath $repo -Recurse -Include *.vb -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\(\.claude|\.ai-review|Tools|\.git)\\' })
    $callers = @($files | Where-Object { ([IO.File]::ReadAllText($_.FullName, $utf8)) -match 'AllowGoogleCustomerReviews' } | ForEach-Object { $_.Name })
    if ($callers.Count -ne 0) { Add-Failure ('B20 chi allarga la CSP da una pagina: ' + ($callers -join ',')) } else { Write-Host '  ok   B20 nessuna pagina allarga la CSP da sola' }
    $consumers = @($files | Where-Object { ([IO.File]::ReadAllText($_.FullName, $utf8)) -match 'KeepStoreGoogleCustomerReviews\.(ClearPending|TakeSurvey)' } | ForEach-Object { $_.Name })
    if ($consumers.Count -ne 1 -or $consumers[0] -ne 'Page.master.vb') { Add-Failure ('B21 chi consuma il marcatore del sondaggio e legge i dati: ' + ($consumers -join ',')) } else { Write-Host '  ok   B21 il sondaggio si emette e si consuma solo dal master' }

    # (C) mutanti
    $mutants = @(
        @('merchant-fino-a-9-cifre', 'gcr', '[0-9]{1,20}', '[0-9]{1,9}'),
        @('paese-anche-minuscolo', 'gcr', '"^[A-Z]{2}\z"', '"^[A-Za-z]{2}\z"'),
        @('paese-zz-accettato', 'gcr', ' OrElse country = "ZZ"', ''),
        @('marcatore-50-invece-di-20', 'gcr', 'MaxPending As Integer = 20', 'MaxPending As Integer = 50'),
        @('consegna-4-giorni', 'gcr', 'DefaultDeliveryDays As Integer = 5', 'DefaultDeliveryDays As Integer = 4'),
        @('email-con-tag-accettata', 'gcr', '^[^@\s<>""]+@[^@\s<>""]+\.[^@\s<>""]+\z', '^[^@\s]+@[^@\s]+\.[^@\s]+\z'),
        @('email-codificata-html', 'gcr', 'HttpUtility.JavaScriptStringEncode(email)', 'HttpUtility.HtmlEncode(email)'),
        @('data-con-cultura-del-server', 'gcr', 'estimatedDelivery.ToString("yyyy-MM-dd", inv)', 'estimatedDelivery.ToString("yyyy-MM-dd")'),
        @('chiave-con-pezzi-mancanti', 'gcr', 'If companyId <= 0 OrElse utentiId <= 0 OrElse documentId <= 0 Then Return String.Empty', 'If documentId <= 0 Then Return String.Empty'),
        @('marcatore-oltre-il-limite', 'gcr', 'While list.Count > MaxPending', 'While list.Count > MaxPending + 1'),
        @('marcatore-corrispondenza-parziale', 'gcr', 'Return PendingList(current).Contains(key)', 'Return Not String.IsNullOrEmpty(current) AndAlso current.Contains(key)'),
        @('senza-marcatore-si-emette', 'gcr', 'If Not IsPending(session, companyId, utentiId, documentId) Then Return Nothing', ''),
        @('preventivi-ammessi', 'gcr', 'If tipo <> OrderDocumentType Then Return Nothing', ''),
        @('data-del-documento-senza-protezione', 'gcr', ('                        Catch'+[char]10+'                            documentDate = DateTime.Today'+[char]10+''), ('                        Catch'+[char]10+'                            Throw'+[char]10+'')),
        @('a-capo-finale-ammesso', 'gcr', '[0-9]{1,20}\z', '[0-9]{1,20}$'),
        @('documento-senza-utente', 'gcr', 'd.UtentiId=?uid AND ', ''),
        @('paese-di-ripiego-it', 'gcr', 'Dim script As String = BuildOptInScript(merchantId, documentId, email, country,', 'Dim script As String = BuildOptInScript(merchantId, documentId, email, If(country.Length <> 2, "IT", country),'),
        @('csp-stretta-cambiata', 'csp', '"font-src ''self'' data:; "', '"font-src ''self'' data: https:; "'),
        @('host-script-sbagliato', 'csp', 'GoogleScriptHost As String = "https://apis.google.com"', 'GoogleScriptHost As String = "https://www.google.com"'),
        @('host-frame-con-jolly', 'csp', 'GoogleFrameHost As String = "https://www.google.com"', 'GoogleFrameHost As String = "https://*.google.com"'),
        @('script-src-senza-fonti-di-default', 'csp', '" script-src " & DefaultSources & " "', '" script-src ''self'' "'),
        @('frame-src-senza-self', 'csp', 'FrameSources As String = "''self'' data: blob:"', 'FrameSources As String = "data: blob:"'),
        @('csp-allargata-senza-frame', 'csp', 'If (flags And (FlagGoogleSurvey Or FlagGoogleStoreWidget)) <> 0 Then policy &= " frame-src "', 'If False Then policy &= " frame-src "'),
        @('marcatore-per-ogni-documento', 'ord', 'If TipoDoc = KeepStoreGoogleCustomerReviews.OrderDocumentType Then', 'If True Then'),
        @('marcatore-non-scritto', 'ord', 'KeepStoreGoogleCustomerReviews.MarkPending(Me.Session, orderIdentity.CompanyId, orderIdentity.UtentiId, id)', ''),
        @('marcatore-anche-prima-del-commit', 'ord', ('                commitAttempted = True'+[char]10+'                trns.Commit()'), ('                commitAttempted = True'+[char]10+'                KeepStoreGoogleCustomerReviews.MarkPending(Me.Session, orderIdentity.CompanyId, orderIdentity.UtentiId, id)'+[char]10+'                trns.Commit()')),
        @('ricevuta-utente-sbagliato', 'ord', 'documentId, ownerUtentiId, identity.CompanyId)', 'documentId, 1, identity.CompanyId)'),
        @('payreturn-ko-invece-di-ok', 'det', 'Request.QueryString("payreturn")), "ok", StringComparison.OrdinalIgnoreCase)', 'Request.QueryString("payreturn")), "ko", StringComparison.OrdinalIgnoreCase)'),
        @('documento-utente-sbagliato', 'det', ('_authorizedIdentity.UtentiId, _authorizedIdentity.CompanyId)'+[char]10+'            End Using'), ('0, _authorizedIdentity.CompanyId)'+[char]10+'            End Using')),
        @('chiave-morta-ritornata', 'det', 'Fail-closed: nessun impatto sulla pagina del documento.', 'GCR_ShowOptIn_DocId'),
        @('carico-consuma', 'gcr', '            Return New SurveyData(documentId, companyId, utentiId, script)', ('            ClearPending(session, companyId, utentiId, documentId)'+[char]10+'            Return New SurveyData(documentId, companyId, utentiId, script)')),
        @('deposito-senza-interruttore', 'gcr', 'If context Is Nothing OrElse Not IsEnabled() Then Return', 'If context Is Nothing Then Return'),
        @('deposito-in-cache', 'gcr', '            context.Response.Cache.SetNoStore()', ''),
        @('deposito-senza-controllo-dati', 'gcr', 'If data.DocumentId <= 0 OrElse data.CompanyId <= 0 OrElse data.UtentiId <= 0 OrElse String.IsNullOrEmpty(data.Script) Then Return', ''),
        @('lettura-su-ogni-pagina', 'gcr', 'If items Is Nothing OrElse Not IsSurveyPage(appRelativeVirtualPath) Then Return Nothing', 'If items Is Nothing Then Return Nothing'),
        @('pagina-con-prefisso', 'gcr', 'If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True', 'If appRelativeVirtualPath.StartsWith(page, StringComparison.OrdinalIgnoreCase) Then Return True'),
        @('interruttore-sempre-acceso', 'gcr', 'Return text IsNot Nothing AndAlso String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)', 'Return True'),
        @('interruttore-con-altro-nome', 'gcr', 'EnabledSettingName As String = "KeepStore.GoogleSurvey.Enabled"', 'EnabledSettingName As String = "KeepStore.GoogleStoreWidget.Enabled"'),
        @('ricevuta-anche-per-preventivi', 'ord', 'If documentType = KeepStoreGoogleCustomerReviews.OrderDocumentType Then', 'If True Then'),
        @('ricevuta-con-il-vecchio-segnaposto', 'ord', ('        If documentType = KeepStoreGoogleCustomerReviews.OrderDocumentType Then'), ('        litGoogleCustomerReviews.Text = String.Empty'+[char]10+'        If documentType = KeepStoreGoogleCustomerReviews.OrderDocumentType Then')),
        @('segnaposto-ritorna', 'aspx', '<asp:Literal ID="litOrderReceipt" runat="server"></asp:Literal>', ('<asp:Literal ID="litOrderReceipt" runat="server"></asp:Literal>'+[char]10+'<asp:Literal ID="litGoogleCustomerReviews" runat="server"></asp:Literal>')),
        @('dettaglio-allarga-la-csp', 'det', 'KeepStoreGoogleCustomerReviews.TryDeposit(c, HttpContext.Current, idDocumento,', ('KeepStoreSecurity.AllowGoogleCustomerReviews(Response)'+[char]10+'                KeepStoreGoogleCustomerReviews.TryDeposit(c, HttpContext.Current, idDocumento,')),
        @('dettaglio-senza-scope', 'det', ('    Private Sub TryDepositGoogleCustomerReviewsOptIn(ByVal idDocumento As Integer)'+[char]10+'        If idDocumento <> _authorizedDocumentId OrElse Not IsAuthorizedDocumentScopeCurrent() Then Return'), ('    Private Sub TryDepositGoogleCustomerReviewsOptIn(ByVal idDocumento As Integer)'))
    )
    if (-not $SkipMutants -and $failures.Count -eq 0) {
        Write-Host '(C) mutanti'
        $killed = 0
        foreach ($m in $mutants) {
            $name = $m[0]; $file = $m[1]; $find = $m[2]; $rep = $m[3]
            $src = @{ csp = $cspSrc; gcr = $gcrSrc; sec = $secSrc; ord = $ordVb; aspx = $ordAspx; det = $detVb }
            if (-not $src[$file].Contains($find)) { Add-Failure ('mutante ' + $name + ': testo da mutare non trovato'); continue }
            $src[$file] = $src[$file].Replace($find, $rep)
            $dead = $false
            if ($file -eq 'csp' -or $file -eq 'gcr') {
                $mr = Run-Unit $src['csp'] $src['gcr']
                if (-not $mr.Compiled) { Add-Failure ('mutante ' + $name + ' non compila (uccisione falsa)'); continue }
                if ($mr.Fails.Count -gt 0 -or $mr.Code -ne 0) { $dead = $true }
            }
            if (-not $dead) {
                $sf2 = @(Get-SourceFailures $src['csp'] $src['gcr'] $src['sec'] $src['ord'] $src['aspx'] $src['det'])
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

if ($failures.Count -gt 0) { Write-Host ('GOOGLE_CUSTOMER_REVIEWS_OPTIN FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'GOOGLE_CUSTOMER_REVIEWS_OPTIN PASS'
