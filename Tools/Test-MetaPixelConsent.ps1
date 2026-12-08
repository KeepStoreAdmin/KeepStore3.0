[CmdletBinding()]
param([switch]$SkipMutants)

# META-PIXEL-1A (primo taglio) - consenso del visitatore, banner, pixel di Meta (PageView) spento di default, CSP composta, Referrer-Policy.
# (A) prova unitaria: App_Code\KeepStoreContentSecurityPolicy.vb + KeepStoreConsent.vb + KeepStoreMetaPixel.vb + Tools\MetaPixelConsentHarness.vb (compilati insieme).
# (B) controlli sul sorgente di Page.master(.vb), KeepStoreSecurity.vb, consent.aspx.vb, KeepStoreMetaPixelData.vb, SiteFooter.ascx, ks-consent.css/js. (C) mutanti su A e B.
# Nessuna rete, nessun database. Solo ASCII (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Repo([string]$rel) { return ([IO.File]::ReadAllText((Join-Path $repo $rel), $utf8)).Replace("`r`n", "`n") }

$cspSrc = Read-Repo 'App_Code\KeepStoreContentSecurityPolicy.vb'
$dataSrc = Read-Repo 'App_Code\KeepStoreMetaPixelData.vb'
$secSrc = Read-Repo 'App_Code\KeepStoreSecurity.vb'
$mvbSrc = Read-Repo 'Page.master.vb'
$masSrc = Read-Repo 'Page.master'
$consSrc = Read-Repo 'consent.aspx.vb'
$footSrc = Read-Repo 'Public\ui\controls\SiteFooter.ascx'
$footVbSrc = Read-Repo 'Public\ui\controls\SiteFooter.ascx.vb'
$cssSrc = Read-Repo 'Public\assets\keepstore\css\ks-consent.css'
$jsSrc = Read-Repo 'Public\assets\keepstore\js\ks-consent.js'
$hostSrc = Read-Repo 'App_Code\StorefrontCanonicalHostPolicy.vb'
$tenantSrc = Read-Repo 'App_Code\StorefrontSeoTenantContext.vb'
$conSrc = Read-Repo 'App_Code\KeepStoreConsent.vb'
$pxSrc = Read-Repo 'App_Code\KeepStoreMetaPixel.vb'
$policySrc = Read-Repo 'App_Code\StorefrontCanonicalHostPolicy.vb'
$artSrc = Read-Repo 'articolo.aspx.vb'
$artAspx = Read-Repo 'articolo.aspx'
$ppSrc = Read-Repo 'App_Code\KeepStoreMetaPixelPurchase.vb'
$ordVb = Read-Repo 'ordine.aspx.vb'
$ordAsp = Read-Repo 'ordine.aspx'
$docVb = Read-Repo 'documentidettaglio.aspx.vb'
$aggAsp = Read-Repo 'aggiungi.aspx'
$aggVb = Read-Repo 'aggiungi.aspx.vb'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('KsMeta-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Add-Failure([string]$m) { $failures.Add($m); Write-Host ('  FAIL ' + $m) }

function Run-Unit([string]$csp, [string]$con, [string]$px) {
    $dir = Join-Path $tmp ([Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir | Out-Null
    $a = Join-Path $dir 'KeepStoreContentSecurityPolicy.vb'; $b = Join-Path $dir 'KeepStoreConsent.vb'; $c = Join-Path $dir 'KeepStoreMetaPixel.vb'
    [IO.File]::WriteAllText($a, $csp, $utf8); [IO.File]::WriteAllText($b, $con, $utf8); [IO.File]::WriteAllText($c, $px, $utf8)
    $exe = Join-Path $dir 'h.exe'
    $out = & $vbc /nologo /target:exe /optionstrict+ /optionexplicit+ ('/out:' + $exe) /reference:System.dll /reference:System.Core.dll /reference:System.Web.dll /reference:System.Configuration.dll $a $b $c (Join-Path $PSScriptRoot 'MetaPixelConsentHarness.vb') 2>&1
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
function Get-SourceFailures($s) {
    $f = New-Object System.Collections.Generic.List[string]
    $third = Get-Body $s.mvb 'Private Sub PrepareThirdPartyScripts\(\)'
    foreach ($g in @('If pixelId.Length > 0 Then state = KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta)',
                     'If pixelId.Length > 0 AndAlso state = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreMetaPixel.IsPixelPage(path) Then pixelScript = KeepStoreMetaPixel.BuildPixelScript(pixelId, KeepStoreMetaPixel.TakeViewContentCall(Context.Items, path))',
                     'If pixelScript.Length > 0 Then flags = flags Or KeepStoreContentSecurityPolicy.FlagMetaPixel',
                     'If scopes.Length > 0 AndAlso Not KeepStoreConsent.IsBannerExcludedPage(path) AndAlso KeepStoreSecurity.HasContentSecurityPolicy(Response) Then',
                     'Dim visible As Boolean = (KeepStoreConsent.ReadState(Request, scopes) = KeepStoreConsent.ConsentState.None)',
                     'If PopUpfacebook IsNot Nothing Then PopUpfacebook.Visible = False',
                     'PageBody.Attributes("class") = (Convert.ToString(PageBody.Attributes("class")) & " " & KeepStoreConsent.BodyClass).Trim()',
                     'KeepStoreConsent.SafeReturnPath(Request.RawUrl)', 'Response.Cache.SetCacheability(HttpCacheability.Private)')) {
        if (-not $third.Contains($g)) { $f.Add('M1 PrepareThirdPartyScripts deve contenere: ' + $g) }
    }
    $px = Get-Body $s.mvb 'Private Function MetaPixelIdForThisRequest\(\) As String'
    foreach ($g in @('If Not KeepStoreMetaPixel.IsEnabled() Then Return String.Empty', 'If Not IsFinalGetResponse() Then Return String.Empty', 'If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty', 'KeepStoreMetaPixelData.PixelIdForCompany(tenant.CompanyId)')) {
        if (-not $px.Contains($g)) { $f.Add('M2 MetaPixelIdForThisRequest deve contenere: ' + $g) }
    }
    if ($s.mas -notmatch '(?s)<head runat="server">.*<asp:Literal ID="litMetaPixel" runat="server" EnableViewState="False" />.*</head>') { $f.Add('M3 il pixel e un Literal senza ViewState nella head') }
    if ($s.mas -notmatch '<body id="PageBody" runat="server">\s*<asp:Literal ID="litConsentBanner" runat="server" EnableViewState="False" />\s*<form id="form1" runat="server">') { $f.Add('M4 il banner e un Literal senza ViewState subito dopo body, FUORI da form1') }
    $c = $s.cons
    if ($c -notmatch '(?s)If Not KeepStoreConsent\.IsAnyScopeInUse\(KeepStoreMetaPixel\.IsEnabled\(\), KeepStoreGoogleStoreWidget\.IsEnabled\(\), KeepStoreGoogleCustomerReviews\.IsEnabled\(\), tiktokEnabled:=KeepStoreTikTokPixel\.IsEnabled\(\)\) Then.*?404.*?"POST".*?405.*?IsSameOrigin\(context\.Request\.Headers\("Origin"\), url\.Scheme, url\.Host, url\.Port\).*?403.*?ChoiceFromField\(context\.Request\.Unvalidated\.Form\("c"\)\).*?If choice < 0 Then.*?400.*?If Not KeepStoreConsent\.IsCanonicalScopes\(scopes\) Then.*?400.*?IntersectScopes\(scopes, active\).*?AcceptedForChoice\(choice, shown, context\.Request\.Unvalidated\.Form\.GetValues\("a"\), ok\).*?If Not ok Then.*?400.*?WriteChoice\(context, shown, accepted\).*?303') { $f.Add('M5 consent.aspx: interruttore, solo POST, origine, scelta valida, ambiti comuni con quelli dell azienda, caselle, poi scrittura e 303, in quest ordine') }
    foreach ($g in @('If Not KeepStoreConsent.IsAnyScopeInUse(KeepStoreMetaPixel.IsEnabled(), KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokEnabled:=KeepStoreTikTokPixel.IsEnabled()) Then', 'Dim scopes As String = context.Request.Unvalidated.Form("s")', 'If Not String.Equals(context.Request.HttpMethod, "POST", System.StringComparison.OrdinalIgnoreCase) Then', 'If Not KeepStoreConsent.IsSameOrigin(context.Request.Headers("Origin"), url.Scheme, url.Host, url.Port) Then', 'If choice < 0 Then', 'Dim active As String = KeepStoreConsentHost.ActiveScopesForHost(context)', 'If active.Length = 0 Then', 'Dim shown As String = KeepStoreConsent.IntersectScopes(scopes, active)', 'Dim accepted As String = KeepStoreConsent.AcceptedForChoice(choice, shown, context.Request.Unvalidated.Form.GetValues("a"), ok)', 'r.Write(KeepStoreConsent.BuildManagePageHtml(')) {
        if (-not $c.Contains($g)) { $f.Add('M5b consent.aspx deve contenere la riga: ' + $g) }
    }
    if ($c -notmatch 'r\.Cache\.SetNoStore\(\)' -or $c -notmatch 'KeepStoreConsent\.SafeReturnPath\(context\.Request\.Unvalidated\.Form\("r"\)\)' -or $c -match 'MyBase\.ProcessRequest' -or $c -match '(?i)Session\(') { $f.Add('M6 consent.aspx: no-store, percorso validato, nessun ciclo pagina, nessuna sessione') }
    $w = Get-Body $s.con 'Public Shared Sub WriteChoice\(ByVal context As HttpContext, ByVal shownScopes As String, ByVal acceptedScopes As String\)'
    foreach ($g in @('cookie.Path = "/"', 'cookie.Secure = True', 'cookie.HttpOnly = True', 'cookie.SameSite = SameSiteMode.Lax', 'cookie.Expires = now.AddDays(ValidityDays)', 'If accepted.IndexOf(ScopeMeta) < 0 Then ExpireTrackingCookies(context, MetaTrackingCookieNames, now)', 'If accepted.IndexOf(ScopeTikTok) < 0 Then ExpireTrackingCookies(context, TikTokCookieNamesToExpire(context.Request.Cookies.AllKeys), now)')) {
        if (-not $w.Contains($g)) { $f.Add('M7 WriteChoice deve contenere: ' + $g) }
    }
    if (-not $s.con.Contains('For Each domain As String In TrackingCookieDomains(context.Request.Url.Host)') -or -not $s.con.Contains('MetaTrackingCookieNames As String() = New String() {"_fbp", "_fbc"}')) { $f.Add('M7b scadenza dei cookie di Meta sull host e sui domini padre') }
    if ($s.sec -notmatch 'KeepStoreContentSecurityPolicy\.ReferrerPolicyFor\(CurrentAppRelativePath\(\)\)' -or $s.sec -notmatch 'Public Function HasContentSecurityPolicy' -or $s.sec -notmatch 'Dim wanted As String = KeepStoreContentSecurityPolicy\.Compose\(flags\)') { $f.Add('M8 KeepStoreSecurity: referrer per percorso, CSP composta') }
    if (-not $s.foot.Contains('<asp:PlaceHolder ID="phConsentManage" runat="server" Visible="false"><li><a id="lnkConsentManage" runat="server" class="link ks-consent-manage" data-ks-consent-open>Gestisci cookie</a></li></asp:PlaceHolder>')) { $f.Add('M9 il footer ha Gestisci cookie come link vero, nascosto di partenza') }
    $iBan = $third.IndexOf('If scopes.Length > 0 AndAlso Not KeepStoreConsent.IsBannerExcludedPage(path) AndAlso KeepStoreSecurity.HasContentSecurityPolicy(Response) Then')
    $iHref = $third.IndexOf('Context.Items(KeepStoreConsent.ManageHrefItemKey) = KeepStoreConsent.ManageHref(ResolveUrl("~/consent.aspx"), returnPath)')
    $iCache = $third.IndexOf('Response.Cache.SetCacheability(HttpCacheability.Private)')
    if (-not ($iBan -ge 0 -and $iHref -gt $iBan -and $iCache -gt $iHref) -or -not $third.Contains('Context.Items.Remove(KeepStoreConsent.ManageHrefItemKey)')) { $f.Add('M9b il link Gestisci cookie si prepara solo dentro il ramo del banner (mai sulle pagine escluse) e si toglie se qualcosa va storto') }
    if (-not $third.Contains('KeepStoreConsent.BuildBannerHtml(returnPath, visible, ResolveUrl("~/consent.aspx"), ResolveUrl("~/privacy.aspx"), scopes, KeepStoreConsent.ReadAcceptedScopes(Request), False)')) { $f.Add('M9c il banner riceve le finalita accettate nel cookie (caselle)') }
    $fr = Get-Body $s.footvb 'Protected Overrides Sub Render\(ByVal writer As System\.Web\.UI\.HtmlTextWriter\)'
    if (-not $s.con.Contains('Public Const ManageHrefItemKey As String = "KeepStore:ConsentManageHref"')) { $f.Add('M9e chiave del link nel consenso cambiata: va cambiata anche nel piede') }
    foreach ($g in @('href = Convert.ToString(Context.Items("KeepStore:ConsentManageHref"), System.Globalization.CultureInfo.InvariantCulture)', 'phConsentManage.Visible = href.Length > 0', 'lnkConsentManage.HRef = href', 'MyBase.Render(writer)')) {
        if (-not $fr.Contains($g)) { $f.Add('M9d il piede mostra il link solo con l indirizzo del master, nel suo Render: ' + $g) }
    }
    if ($s.js -match '(?i)fetch\(|XMLHttpRequest|sendBeacon|\.src\s*=|createElement\(.script') { $f.Add('M10 ks-consent.js non fa rete ne carica script') }
    if (-not $s.js.Contains('if (event) { event.preventDefault(); }')) { $f.Add('M11b ks-consent.js apre il banner nella pagina invece di seguire il link') }
    if ($s.js -notmatch 'event\.persisted' -or $s.js -notmatch 'data-ks-consent-open') { $f.Add('M11 ks-consent.js: ricarica dalla cache di navigazione e riapertura') }
    if ($s.css -notmatch '(?s)@media print\s*\{\s*\.ks-consent,\s*\.ks-consent-manage\s*\{\s*display: none !important;') { $f.Add('M12b ks-consent.css: in stampa il banner e il pulsante spariscono') }
    if ($s.css -notmatch '@media print' -or $s.css -notmatch 'max-height: 40vh' -or $s.css -notmatch '(?s)\.ks-consent__btn \{\s*flex: 1 1 140px;\s*min-height: 44px;' -or $s.css -notmatch 'env\(safe-area-inset-bottom' -or $s.css -notmatch 'prefers-reduced-motion') { $f.Add('M12 ks-consent.css: stampa, 40vh, 44 px, area sicura, movimento ridotto') }
    if ($s.data -notmatch 'Dim key As String = CachePrefix & scope' -or $s.data -notmatch 'AddMinutes\(10\)' -or $s.data -notmatch 'AddSeconds\(60\)' -or $s.data -notmatch 'KeepStoreMetaPixel\.PickPixelIds\(' -or $s.data -notmatch 'FROM aziende ORDER BY Id') { $f.Add('M13 ID del pixel: lettura separata, cache per database, 10 minuti, 60 secondi su errore, scelta senza ambiguita') }
    if ($s.tenant -match 'facebook_pixel_id' -or $s.policy -match 'facebook_pixel_id') { $f.Add('M14 l ID del pixel non entra nella query principale delle aziende') }
    if ($s.host -notmatch '"catalog_cart_async\.aspx", "consent\.aspx",') { $f.Add('M15 consent.aspx non si indicizza') }
    if (($s.con + $s.px + $s.data + $s.cons + $s.css + $s.js) -match '(?i)taikun|webaffare|onsus') { $f.Add('M16 nessun cliente nel codice condiviso') }
    if (($s.con + $s.px + $s.cons) -match '[^\x00-\x7F]') { $f.Add('M17 sorgenti VB solo ASCII') }
    # META-PIXEL-1B: ViewContent
    foreach ($g in @('Dim pixelScript As String = String.Empty',
                     'pixelScript = KeepStoreMetaPixel.BuildPixelScript(pixelId, KeepStoreMetaPixel.TakeViewContentCall(Context.Items, path))')) {
        if (-not $third.Contains($g)) { $f.Add('V1 PrepareThirdPartyScripts deve contenere: ' + $g) }
    }
    $load = Get-Body $s.art 'Private Sub LoadPage\('
    $iSeo = $load.IndexOf('        ApplySeo(row)' + "`n")
    $iDep = $load.IndexOf('        DepositMetaPixelViewContent(row)' + "`n")
    if ($iSeo -lt 0 -or $iDep -le $iSeo -or ([regex]::Matches($s.art, 'DepositMetaPixelViewContent\(row\)')).Count -ne 1) { $f.Add('V2 il deposito ViewContent e una sola chiamata, subito dopo ApplySeo(row) in LoadPage') }
    if (($load.Substring($iDep + 1) -split "`n")[1] -notmatch 'BindProductReviews\(\)') { $f.Add('V2b il deposito sta subito dopo ApplySeo e prima delle recensioni') }
    $dep = Get-Body $s.art 'Private Sub DepositMetaPixelViewContent\(ByVal row As DataRow\)'
    foreach ($g in @('If Not KeepStoreMetaPixel.IsEnabled() AndAlso Not KeepStoreTikTokPixel.IsEnabled() Then Return', 'If row Is Nothing OrElse _id <= 0 Then Return', 'If tenant Is Nothing Then Return', 'Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)',
                     'Dim publicPromotion As ProductPromotionEligibilityResult = GetPublicPromotionOnce(row, tenant)', 'publicPromotion.Status <> ProductPromotionEligibilityLoadStatus.Success',
                     'KeepStoreMetaPixel.DepositViewContent(HttpContext.Current.Items, _id, publicPromotion.EffectivePriceGross)')) {
        if (-not $dep.Contains($g)) { $f.Add('V3 DepositMetaPixelViewContent deve contenere: ' + $g) }
    }
    if ($dep -match '(?i)_listino|Session|GetRowDecimal|PrezzoIvato|ResolveEffective|_priceDisplayContext|ResolvePublicProductPromotion') { $f.Add('V4 il deposito usa solo il prezzo pubblico del getter con cache') }
    $jl = Get-Body $s.art 'Private Function BuildProductJsonLd\('
    if (-not $jl.Contains('GetPublicPromotionOnce(row, tenant)') -or $jl.Contains('ResolvePublicProductPromotion(')) { $f.Add('V5 il JSON-LD usa il getter con cache e non il risolutore diretto') }
    $get = Get-Body $s.art 'Private Function GetPublicPromotionOnce\('
    foreach ($g in @('If _publicPromotionResolved Then Return _publicPromotion', '_publicPromotion = ResolvePublicProductPromotion(row, tenant)', '_publicPromotionResolved = True')) {
        if (-not $get.Contains($g)) { $f.Add('V6 GetPublicPromotionOnce deve contenere: ' + $g) }
    }
    $rp = Get-Body $s.art 'Private Function ResolvePublicProductPromotion\('
    foreach ($g in @('If _listino <> tenant.DefaultPriceListId Then', 'publicRow = TryGetProductRowInternal(_id, selectedTcid, True, tenant.DefaultPriceListId)', 'ProductPromotionEligibilityResolver.CreateAnonymousContext(', 'tenant.DefaultPriceListId, Date.Today)', '_id, GetRowInt(publicRow, "TCid", selectedTcid), 1D,')) {
        if (-not $rp.Contains($g)) { $f.Add('V9 ResolvePublicProductPromotion deve contenere: ' + $g) }
    }
    if ($rp -match 'CreateContext\(|Session|_priceDisplayContext') { $f.Add('V9b il risolutore pubblico non usa il contesto del visitatore') }
    if ([regex]::Matches($s.art, 'ResolvePublicProductPromotion\(').Count -ne 2) { $f.Add('V7 il risolutore pubblico ha una sola chiamata (nel getter) e la definizione') }
    if ($s.art -match "fbq\(" -or $s.artAspx -match "fbq\(" -or $s.mvb -match "fbq\(" -or $s.mas -match "fbq\(") { $f.Add('V8 nessun altro fbq nella scheda prodotto e nel master') }
    # META-PIXEL-1C: Purchase
    foreach ($g in @("If pixelId.Length > 0 AndAlso state = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreMetaPixel.IsPurchasePage(path) Then",
                     'purchase = KeepStoreMetaPixel.TakePurchase(Context.Items, path)',
                     'If purchase IsNot Nothing AndAlso purchase.CompanyId = HostCompanyIdForThisRequest() Then',
                     'pixelScript = KeepStoreMetaPixel.BuildPurchaseOnlyScript(pixelId, KeepStoreMetaPixel.BuildPurchaseCall(purchase.DocumentId, purchase.Total, purchase.ArticleIds))',
                     'If flags <> 0 AndAlso Not KeepStoreSecurity.AllowThirdParty(Response, flags) Then Return',
                     'If purchase IsNot Nothing AndAlso pixelScript.Length > 0 Then KeepStoreMetaPixelPurchase.ClearPending(Context.Session, purchase.CompanyId, purchase.UtentiId, purchase.DocumentId)')) {
        if (-not $third.Contains($g)) { $f.Add('P1 PrepareThirdPartyScripts deve contenere: ' + $g) }
    }
    $iGate = $third.IndexOf('KeepStoreSecurity.AllowThirdParty(Response, flags)')
    $iText = $third.IndexOf('litMetaPixel.Text = pixelScript')
    $iClear = $third.IndexOf('KeepStoreMetaPixelPurchase.ClearPending(')
    if (-not ($iGate -ge 0 -and $iText -gt $iGate -and $iClear -gt $iText) -or ([regex]::Matches($s.mvb, 'KeepStoreMetaPixelPurchase\.ClearPending\(')).Count -ne 1) { $f.Add('P1b il marcatore si consuma una sola volta, nel master, dopo il gate della CSP e lo snippet') }
    $pm = Get-Body $s.pp 'Public Shared Sub MarkPending\('
    foreach ($g in @('If Not KeepStoreMetaPixel.IsEnabled() Then Return', 'Dim key As String = KeepStoreGoogleCustomerReviews.PendingKey(companyId, utentiId, documentId)', 'PendingSessionKey) = KeepStoreGoogleCustomerReviews.PendingAdd(')) {
        if (-not $pm.Contains($g)) { $f.Add('P2 MarkPending deve contenere: ' + $g) }
    }
    if (-not $s.pp.Contains('PendingSessionKey As String = "KeepStore:MetaPixel:Purchase"')) { $f.Add('P2b la chiave di sessione non e quella di Google') }
    $pl = Get-Body $s.pp 'Public Shared Function TryLoad\('
    foreach ($g in @('If conn Is Nothing OrElse Not KeepStoreMetaPixel.IsEnabled() Then Return Nothing',
                     'If Not IsPending(session, companyId, utentiId, documentId) Then Return Nothing',
                     'WHERE d.id=?id AND d.UtentiId=?uid AND d.AziendeId=?aziendaId AND p.id IS NOT NULL LIMIT 1',
                     'CAST(COALESCE(pie.TotaleDocumento,0) AS DECIMAL(15,5))',
                     'paid = (Convert.ToInt32(dr("pagato"), CultureInfo.InvariantCulture) = 1)',
                     'If Not KeepStoreMetaPixel.IsPurchaseAllowed(documentType, online, paid) Then Return Nothing',
                     'WHERE DocumentiId=?id AND COALESCE(ArticoliId,0)>0 ORDER BY id')) {
        if (-not $pl.Contains($g)) { $f.Add('P3 TryLoad deve contenere: ' + $g) }
    }
    if ($pl -match 'SpGratis') { $f.Add('P3c le righe con spedizione gratuita sono articoli veri e restano nell evento') }
    if ($pl -match 'ClearPending\(' -or $pl -match '(?i)payreturn|Session\(') { $f.Add('P3b TryLoad non consuma il marcatore e non guarda payreturn') }
    $pd = Get-Body $s.pp 'Public Shared Sub TryDeposit\('
    foreach ($g in @('KeepStoreMetaPixel.DepositPurchase(context.Items, data)', 'context.Response.Cache.SetCacheability(HttpCacheability.Private)', 'context.Response.Cache.SetNoStore()')) {
        if (-not $pd.Contains($g)) { $f.Add('P4 TryDeposit deve contenere: ' + $g) }
    }
    $iMk = $s.ordvb.IndexOf('KeepStoreMetaPixelPurchase.MarkPending(Me.Session, orderIdentity.CompanyId, orderIdentity.UtentiId, id)')
    $iCm = $s.ordvb.IndexOf('commitCompleted = True')
    if ($iCm -lt 0 -or $iMk -le $iCm -or ([regex]::Matches($s.ordvb, 'KeepStoreMetaPixelPurchase\.MarkPending\(')).Count -ne 1 -or -not $s.ordvb.Contains("If TipoDoc = KeepStoreMetaPixel.OrderDocumentType Then`n                    KeepStoreMetaPixelPurchase.MarkPending(")) { $f.Add('P5 il marcatore si scrive una volta, dopo il commit, solo per un ordine') }
    $rc = Get-Body $s.ordvb 'Private Function RenderCompletedOrder\('
    if (-not $rc.Contains("If documentType = KeepStoreMetaPixel.OrderDocumentType Then`n            KeepStoreMetaPixelPurchase.TryDeposit(conn, HttpContext.Current, documentId, ownerUtentiId, identity.CompanyId)") -or ([regex]::Matches($s.ordvb, 'KeepStoreMetaPixelPurchase\.TryDeposit\(')).Count -ne 1) { $f.Add('P6 la ricevuta deposita i dati una sola volta, solo per un ordine, con utente e azienda dell identita') }
    if (($s.ordvb + $s.ordasp + $s.aggvb + $s.aggasp) -match '(?i)facebook|fbq\(|ks_fb_pixel|idsFbPixelsSku') { $f.Add('P7 nessun vecchio pixel in ordine e aggiungi') }
    if (-not $s.docvb.Contains("TryDepositGoogleCustomerReviewsOptIn(_authorizedDocumentId)`n            TryDepositMetaPixelPurchase(_authorizedDocumentId)") -or ([regex]::Matches($s.docvb, 'TryDepositMetaPixelPurchase\(')).Count -ne 2) { $f.Add('P8 documentidettaglio deposita una volta, nel primo caricamento') }
    $dd = Get-Body $s.docvb 'Private Sub TryDepositMetaPixelPurchase\('
    foreach ($g in @('If idDocumento <> _authorizedDocumentId OrElse Not IsAuthorizedDocumentScopeCurrent() Then Return', 'If _authorizedIdentity Is Nothing Then Return', 'KeepStoreMetaPixelPurchase.TryDeposit(c, HttpContext.Current, idDocumento, _authorizedIdentity.UtentiId, _authorizedIdentity.CompanyId)')) {
        if (-not $dd.Contains($g)) { $f.Add('P8b TryDepositMetaPixelPurchase deve contenere: ' + $g) }
    }
    if ($dd -match '(?i)payreturn') { $f.Add('P8c il deposito non dipende da payreturn') }
    # META-PIXEL-1D: widget e sondaggio di Google dopo il consenso
    if ($s.sec -match 'AllowGoogleCustomerReviews|GoogleSurveyItemsKey|IsGoogleSurveyRequested') { $f.Add('D0 la pagina non allarga piu la CSP da sola: niente nota ne funzione dedicata nel codice di sicurezza') }
    foreach ($g in @('Dim googleMerchantId As String = HostGoogleMerchantId()',
                     'If googleMerchantId.Length > 0 AndAlso KeepStoreGoogleCustomerReviews.IsEnabled() AndAlso KeepStoreGoogleCustomerReviews.IsSurveyPage(path) AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeSurvey) = KeepStoreConsent.ConsentState.Accepted Then',
                     'survey = KeepStoreGoogleCustomerReviews.TakeSurvey(Context.Items, path)',
                     'If survey IsNot Nothing AndAlso survey.CompanyId <> HostCompanyIdForThisRequest() Then survey = Nothing',
                     'Dim scopes As String = KeepStoreConsent.ScopesFor(pixelId, googleMerchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokPixelId:=tiktokPixelId)',
                     'If surveyScript.Length > 0 Then flags = flags Or KeepStoreContentSecurityPolicy.FlagGoogleSurvey',
                     'litGoogleSurvey.Text = surveyScript',
                     'If survey IsNot Nothing AndAlso surveyScript.Length > 0 Then KeepStoreGoogleCustomerReviews.ClearPending(Context.Session, survey.CompanyId, survey.UtentiId, survey.DocumentId)')) {
        if (-not $third.Contains($g)) { $f.Add('D1 PrepareThirdPartyScripts deve contenere: ' + $g) }
    }
    $iGate2 = $third.IndexOf('KeepStoreSecurity.AllowThirdParty(Response, flags)')
    $iSText = $third.IndexOf('litGoogleSurvey.Text = surveyScript')
    $iSClear = $third.IndexOf('KeepStoreGoogleCustomerReviews.ClearPending(')
    if (-not ($iGate2 -ge 0 -and $iSText -gt $iGate2 -and $iSClear -gt $iSText) -or ([regex]::Matches($s.mvb, 'KeepStoreGoogleCustomerReviews\.ClearPending\(')).Count -ne 1) { $f.Add('D2 il marcatore del sondaggio si consuma una sola volta, nel master, dopo il gate della CSP e lo snippet') }
    $wi = Get-Body $s.mvb 'Private Function GoogleStoreWidgetScript\(\) As String'
    $iWc = $wi.IndexOf('If KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeWidget) <> KeepStoreConsent.ConsentState.Accepted Then Return String.Empty')
    $iWm = $wi.IndexOf('KeepStoreGoogleStoreWidgetData.MerchantIdForCompany(')
    if ($iWc -lt 0 -or $iWm -le $iWc) { $f.Add('D3 il widget di Google richiede il consenso (ambito w) prima di leggere azienda e ID') }
    $hm = Get-Body $s.mvb 'Private Function HostGoogleMerchantId\(\) As String'
    foreach ($g in @('If Not KeepStoreGoogleStoreWidget.IsEnabled() AndAlso Not KeepStoreGoogleCustomerReviews.IsEnabled() Then Return String.Empty', 'If Not IsFinalGetResponse() Then Return String.Empty', 'If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty', 'KeepStoreGoogleStoreWidgetData.MerchantIdForCompany(tenant.CompanyId)')) {
        if (-not $hm.Contains($g)) { $f.Add('D4 HostGoogleMerchantId deve contenere: ' + $g) }
    }
    if ($s.mas -notmatch '<asp:Literal ID="litGoogleSurvey" runat="server" EnableViewState="False" />\s*</body>') { $f.Add('D5 il sondaggio e un Literal senza ViewState in fondo al corpo') }
    if ($s.mvb -match 'KeepStoreSecurity\.IsGoogleSurveyRequested|surveyBit') { $f.Add('D6 il master non usa piu la nota della pagina') }
    return $f
}

try {
    Write-Host '(A) prova unitaria'
    $r = Run-Unit $cspSrc $conSrc $pxSrc
    if (-not $r.Compiled) { Add-Failure ('A0 il codice compila con il collaudo: ' + $r.Text) }
    elseif ($r.Fails.Count -gt 0 -or $r.Code -ne 0) { foreach ($x in $r.Fails) { Add-Failure ('A1 ' + $x) } }
    else { Write-Host ('  ok   A1 casi unitari: ' + (@($r.Lines | Where-Object { $_ -like 'ok *' }).Count)) }

    Write-Host '(B) sorgente'
    $src = @{ csp = $cspSrc; con = $conSrc; px = $pxSrc; data = $dataSrc; sec = $secSrc; mvb = $mvbSrc; mas = $masSrc; cons = $consSrc; foot = $footSrc; footvb = $footVbSrc; css = $cssSrc; js = $jsSrc; host = $hostSrc; tenant = $tenantSrc; policy = $policySrc; art = $artSrc; artAspx = $artAspx; pp = $ppSrc; ordvb = $ordVb; ordasp = $ordAsp; docvb = $docVb; aggasp = $aggAsp; aggvb = $aggVb }
    $sf = @(Get-SourceFailures $src)
    foreach ($x in $sf) { Add-Failure $x }
    if ($sf.Count -eq 0) { Write-Host '  ok   B controlli sul sorgente' }
    $thirdCallers = @(Get-ChildItem -LiteralPath $repo -Recurse -Include *.vb -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\(\.claude|\.ai-review|Tools|\.git)\\' } | Where-Object { ([IO.File]::ReadAllText($_.FullName, $utf8)) -match 'KeepStoreMetaPixel\.(BuildPixelScript|BuildPurchaseOnlyScript)' } | ForEach-Object { $_.Name })
    if ($thirdCallers.Count -ne 1 -or $thirdCallers[0] -ne 'Page.master.vb') { Add-Failure ('B20 chi emette il pixel: ' + ($thirdCallers -join ',')) } else { Write-Host '  ok   B20 il pixel si emette solo da Page.master' }

    # (C) mutanti
    $mutants = @(
        @('cookie-un-anno', 'con', 'ValidityDays As Integer = 183', 'ValidityDays As Integer = 365'),
        @('versione-2', 'con', 'Version As String = "v3"', 'Version As String = "v2"'),
        @('v2-ancora-valida', 'con', '"^v3:((?=[mstw])', '"^v[23]:((?=[mstw])'),
        @('ambito-ignorato', 'con', 'If Not ScopesCover(m.Groups(1).Value, requiredScopes) Then Return ConsentState.None', ''),
        @('tutti-diventa-almeno-uno', 'con', 'If accepted <> "-" AndAlso ScopesCover(accepted, requiredScopes) Then Return ConsentState.Accepted', 'If accepted <> "-" AndAlso accepted.IndexOf(requiredScopes(0)) >= 0 Then Return ConsentState.Accepted'),
        @('accettati-non-compresi-nei-mostrati', 'con', 'If accepted <> "-" AndAlso Not ScopesCover(m.Groups(1).Value, accepted) Then Return Nothing', ''),
        @('caselle-doppioni-ammessi', 'con', ' OrElse picked.IndexOf(v(0)) >= 0 Then Return String.Empty', ' Then Return String.Empty'),
        @('caselle-non-mostrate-ammesse', 'con', ' OrElse shown.IndexOf(v(0)) < 0 OrElse', ' OrElse'),
        @('caselle-dallo-stato-aggregato', 'con', 'If accepted.IndexOf(ch) >= 0 Then sb.Append(" checked=""checked""")', 'If accepted.Length > 0 Then sb.Append(" checked=""checked""")'),
        @('caselle-gia-spuntate', 'con', 'If accepted.IndexOf(ch) >= 0 Then sb.Append(" checked=""checked""")', 'sb.Append(" checked=""checked""")'),
        @('pannello-sempre-aperto', 'con', 'If openConfigure Then sb.Append(" open=""open""")', 'sb.Append(" open=""open""")'),
        @('salva-nel-modulo-rapido', 'con', '<button type=""submit"" name=""c"" value=""1"" class=""ks-consent__btn"">Accetta tutti</button>")', '<button type=""submit"" name=""c"" value=""1"" class=""ks-consent__btn"">Accetta tutti</button><button type=""submit"" name=""c"" value=""p"" class=""ks-consent__btn"">Salva le scelte</button>")'),
        @('link-gestione-non-codificato', 'con', 'Return endpointUrl & "?r=" & HttpUtility.UrlEncode(SafeReturnPath(returnPath))', 'Return endpointUrl & "?r=" & returnPath'),
        @('pagina-gestione-indicizzabile', 'con', 'sb.AppendLine("<meta name=""robots"" content=""noindex, nofollow"" />")', ''),
        @('scelta-p-non-ammessa', 'con', '        If value = "p" Then Return 2', ''),
        @('ambito-solo-il-primo-richiesto', 'con', '            If recorded.IndexOf(ch) < 0 Then Return False', '            Return recorded.IndexOf(ch) >= 0'),
        @('ambiti-in-qualunque-ordine', 'con', '"^(?=[mstw])m?s?t?w?\z"', '"^[mstw]{1,4}\z"'),
        @('ambiti-vuoti-ammessi', 'con', '"^(?=[mstw])m?s?t?w?\z"', '"^m?s?t?w?\z"'),
        @('consenso-in-uso-solo-meta', 'con', 'Return metaEnabled OrElse widgetEnabled OrElse surveyEnabled', 'Return metaEnabled'),
        @('testo-senza-meta', 'con', 'Return "Con il tuo consenso usiamo il pixel di Meta e inviamo a Meta,', 'Return "Con il tuo consenso usiamo il pixel di X e inviamo a X,'),
        @('testo-meta-senza-server', 'con', 'anche dal nostro server, i dati dei tuoi acquisti (importo e articoli), l&rsquo;indirizzo IP e il tipo di browser,', 'i dati delle visite,'),
        @('testo-senza-widget', 'con', 'Return "Con il tuo consenso mostriamo il widget del negozio di Google,', 'Return "Con il tuo consenso mostriamo un riquadro,'),
        @('testo-senza-sondaggio', 'con', 'inviamo a Google la tua e-mail e i dati dell&rsquo;ordine', 'inviamo a Google alcuni dati'),
        @('banner-senza-ambiti-nel-modulo', 'con', '"<input type=""hidden"" name=""s"" value=""" & HttpUtility.HtmlEncode(validScopes) & """ />"', '""'),
        @('endpoint-senza-controllo-ambiti', 'cons', 'If Not KeepStoreConsent.IsCanonicalScopes(scopes) Then', 'If False Then'),
        @('endpoint-ambiti-fissi', 'cons', 'KeepStoreConsent.WriteChoice(context, shown, accepted)', 'KeepStoreConsent.WriteChoice(context, "m", accepted)'),
        @('endpoint-ambiti-del-browser', 'cons', 'Dim shown As String = KeepStoreConsent.IntersectScopes(scopes, active)', 'Dim shown As String = scopes'),
        @('endpoint-caselle-senza-controllo', 'cons', '                If Not ok Then', '                If False Then'),
        @('accetta-tutti-anche-col-rifiuto', 'con', '        If choice = 0 Then', '        If choice = -9 Then'),
        @('caselle-anche-con-accetta-tutti', 'con', '        If choice = 1 Then', '        If choice = -9 Then'),
        @('endpoint-get-senza-azienda', 'cons', '            If active.Length = 0 Then', '            If False Then'),
        @('endpoint-attivo-solo-per-meta', 'cons', 'KeepStoreMetaPixel.IsEnabled(), KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokEnabled:=', 'KeepStoreMetaPixel.IsEnabled(), False, False, tiktokEnabled:='),
        @('tolleranza-futura-10-minuti', 'con', 'FutureSkewSeconds As Integer = 300', 'FutureSkewSeconds As Integer = 600'),
        @('epoca-futura-ammessa', 'con', 'If epoch > now + FutureSkewSeconds Then Return Nothing', ''),
        @('scelta-scaduta-ammessa', 'con', 'If now - epoch > CLng(ValidityDays) * 86400L Then Return Nothing', ''),
        @('stato-invertito', 'con', 'ScopesCover(accepted, requiredScopes) Then Return ConsentState.Accepted', 'ScopesCover(accepted, requiredScopes) Then Return ConsentState.Rejected'),
        @('epoca-con-zero-iniziale', 'con', '([1-9][0-9]{0,15})\z', '([0-9]{1,16})\z'),
        @('valore-con-coda-ammesso', 'con', '[0-9]{0,15})\z"', '[0-9]{0,15})$"'),
        @('origine-con-confronto-parziale', 'con', 'Return String.Equals(originHeader, expected, StringComparison.OrdinalIgnoreCase)', 'Return originHeader.StartsWith(expected, StringComparison.OrdinalIgnoreCase)'),
        @('porta-di-default-ignorata', 'con', 'If port > 0 AndAlso port <> defaultPort Then expected &= ":" & port.ToString(CultureInfo.InvariantCulture)', ''),
        @('ritorno-con-doppia-barra', 'con', 'If raw.StartsWith("//", StringComparison.Ordinal) Then Return "/"', ''),
        @('ritorno-lungo-ammesso', 'con', 'If String.IsNullOrEmpty(raw) OrElse raw.Length > 2048 Then Return "/"', 'If String.IsNullOrEmpty(raw) Then Return "/"'),
        @('ritorno-sull-endpoint', 'con', 'If raw.StartsWith(EndpointPath, StringComparison.OrdinalIgnoreCase) Then Return "/"', ''),
        @('chiudi-vale-accetta', 'con', 'If value = "1" Then Return 1', 'If value = "1" OrElse value = "x" Then Return 1'),
        @('chiusura-non-rifiuta', 'con', 'If value = "0" OrElse value = "x" Then Return 0', 'If value = "0" Then Return 0'),
        @('banner-pagina-ordine', 'con', '"~/ordine.aspx", ', ''),
        @('banner-pagina-token', 'con', '"~/resetpassword.aspx", ', ''),
        @('cookie-senza-padre', 'con', 'For i As Integer = 1 To labels.Length - 2', 'For i As Integer = 1 To 0'),
        @('banner-pulsanti-diversi', 'con', 'class=""ks-consent__btn"">Accetta', 'class=""ks-consent__btn ks-consent__btn--primary"">Accetta'),
        @('banner-senza-chiusura-che-rifiuta', 'con', 'name=""c"" value=""x"" class=""ks-consent__close""', 'name=""c"" value=""1"" class=""ks-consent__close""'),
        @('banner-nascosto-sempre', 'con', 'If Not visible Then sb.Append(" hidden=""hidden""")', 'sb.Append(" hidden=""hidden""")'),
        @('banner-ritorno-non-codificato', 'con', '"<input type=""hidden"" name=""r"" value=""" & HttpUtility.HtmlEncode(returnPath) & """ />"', '"<input type=""hidden"" name=""r"" value=""" & returnPath & """ />"'),
        @('cookie-senza-secure', 'con', 'cookie.Secure = True', 'cookie.Secure = False'),
        @('cookie-senza-httponly', 'con', 'cookie.HttpOnly = True', 'cookie.HttpOnly = False'),
        @('cookie-senza-samesite', 'con', 'cookie.SameSite = SameSiteMode.Lax', 'cookie.SameSite = SameSiteMode.None'),
        @('rifiuto-senza-scadenza-dei-cookie-meta', 'con', 'If accepted.IndexOf(ScopeMeta) < 0 Then', 'If False Then'),
        @('cookie-meta-scaduti-solo-col-rifiuto-totale', 'con', 'If accepted.IndexOf(ScopeMeta) < 0 Then', 'If accepted.Length = 0 Then'),
        @('interruttore-sempre-acceso', 'px', 'Return text IsNot Nothing AndAlso String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)', 'Return True'),
        @('pagina-carrello-ammessa', 'px', '{"~/default.aspx", "~/articoli.aspx", ProductPage}', '{"~/default.aspx", "~/articoli.aspx", ProductPage, "~/carrello.aspx"}'),
        @('pagina-con-prefisso', 'px', 'If String.Equals(appRelativeVirtualPath, page, StringComparison.OrdinalIgnoreCase) Then Return True', 'If appRelativeVirtualPath.StartsWith(page, StringComparison.OrdinalIgnoreCase) Then Return True'),
        @('id-con-zero-iniziale', 'px', '^[1-9][0-9]{9,16}\z', '^[0-9]{10,17}\z'),
        @('id-fino-a-9-cifre', 'px', '[1-9][0-9]{9,16}', '[1-9][0-9]{8,16}'),
        @('elenco-con-id-su-piu-righe', 'px', ' OrElse counts(row.Key) <> 1', ''),
        @('elenco-senza-trim', 'px', 'ParsePixelId(If(row.Value, String.Empty).Trim())', 'ParsePixelId(If(row.Value, String.Empty))'),
        @('snippet-con-autoconfig-dopo-init', 'px', ('        sb.AppendLine("fbq(''set'',''autoConfig'',false,''" & pixelId & "'');")'+[char]10+'        sb.AppendLine("fbq(''init'',''" & pixelId & "'');")'), ('        sb.AppendLine("fbq(''init'',''" & pixelId & "'');")'+[char]10+'        sb.AppendLine("fbq(''set'',''autoConfig'',false,''" & pixelId & "'');")')),
        @('snippet-con-raccolta-automatica', 'px', 'fbq(''set'',''autoConfig'',false,''', 'fbq(''set'',''autoConfig'',true,'''),
        @('snippet-senza-pageview', 'px', '        sb.AppendLine("fbq(''track'',''PageView'');")', ''),
        @('snippet-id-non-validato', 'px', 'If String.IsNullOrEmpty(pixelId) OrElse ParsePixelId(pixelId) <> pixelId Then Return String.Empty', 'If String.IsNullOrEmpty(pixelId) Then Return String.Empty'),
        @('meta-script-host-sbagliato', 'csp', 'MetaScriptHost As String = "https://connect.facebook.net"', 'MetaScriptHost As String = "https://www.facebook.com"'),
        @('meta-immagini-non-ammesse', 'csp', 'If((flags And FlagMetaPixel) <> 0, " " & MetaImageHost, "")', 'If(False, " " & MetaImageHost, "")'),
        @('meta-script-non-ammesso', 'csp', 'If (flags And FlagMetaPixel) <> 0 Then scripts.Add(MetaScriptHost)', ''),
        @('google-sondaggio-non-ammesso', 'csp', 'If (flags And FlagGoogleSurvey) <> 0 Then scripts.Add(GoogleScriptHost)', ''),
        @('google-widget-non-ammesso', 'csp', 'If (flags And FlagGoogleStoreWidget) <> 0 Then scripts.Add(GoogleStoreWidgetScriptHost)', ''),
        @('frame-anche-per-meta', 'csp', 'If (flags And (FlagGoogleSurvey Or FlagGoogleStoreWidget)) <> 0 Then policy', 'If (flags And (FlagGoogleSurvey Or FlagGoogleStoreWidget Or FlagMetaPixel)) <> 0 Then policy'),
        @('referrer-senza-la-reimpostazione-password', 'csp', '"~/resetpassword.aspx", ', ''),
        @('referrer-senza-il-checkout', 'csp', '"~/ordine.aspx", ', ''),
        @('referrer-senza-la-banca', 'csp', '"~/bancasella.aspx", ', ''),
        @('referrer-lista-con-no-referrer', 'csp', 'Return OriginOnlyReferrerPolicy', 'Return "no-referrer"'),
        @('referrer-sempre-no-referrer', 'csp', 'Return DefaultReferrerPolicy', 'Return "no-referrer"'),
        @('referrer-non-per-percorso', 'sec', 'KeepStoreContentSecurityPolicy.ReferrerPolicyFor(CurrentAppRelativePath())', '"strict-origin-when-cross-origin"'),
        @('csp-composta-con-un-solo-terzo', 'sec', 'Dim wanted As String = KeepStoreContentSecurityPolicy.Compose(flags)', 'Dim wanted As String = KeepStoreContentSecurityPolicy.Compose(flags And 4)'),
        @('endpoint-sempre-attivo', 'cons', 'If Not KeepStoreConsent.IsAnyScopeInUse(KeepStoreMetaPixel.IsEnabled(), KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokEnabled:=KeepStoreTikTokPixel.IsEnabled()) Then', 'If False Then'),
        @('endpoint-anche-con-get', 'cons', 'If Not String.Equals(context.Request.HttpMethod, "POST", System.StringComparison.OrdinalIgnoreCase) Then', 'If False Then'),
        @('endpoint-senza-origine', 'cons', 'If Not KeepStoreConsent.IsSameOrigin(context.Request.Headers("Origin"), url.Scheme, url.Host, url.Port) Then', 'If False Then'),
        @('endpoint-scelta-non-controllata', 'cons', 'If choice < 0 Then', 'If False Then'),
        @('endpoint-ritorno-libero', 'cons', 'KeepStoreConsent.SafeReturnPath(context.Request.Unvalidated.Form("r"))', 'context.Request.Unvalidated.Form("r")'),
        @('endpoint-in-cache', 'cons', '        r.Cache.SetNoStore()', ''),
        @('endpoint-senza-303', 'cons', 'r.StatusCode = 303', 'r.StatusCode = 302'),
        @('endpoint-con-ciclo-pagina', 'cons', '            r.AddHeader("Location", KeepStoreConsent.SafeReturnPath(context.Request.Unvalidated.Form("r")))', ('            r.AddHeader("Location", KeepStoreConsent.SafeReturnPath(context.Request.Unvalidated.Form("r")))'+[char]10+'            MyBase.ProcessRequest(context)')),
        @('cache-senza-database', 'data', 'Dim key As String = CachePrefix & scope', 'Dim key As String = CachePrefix'),
        @('errore-in-cache-per-10-minuti', 'data', 'DateTime.UtcNow.AddSeconds(60)', 'DateTime.UtcNow.AddMinutes(10)'),
        @('pixel-senza-consenso', 'mvb', 'AndAlso state = KeepStoreConsent.ConsentState.Accepted AndAlso', 'AndAlso'),
        @('pixel-con-consenso-rifiutato', 'mvb', 'state = KeepStoreConsent.ConsentState.Accepted', 'state <> KeepStoreConsent.ConsentState.None'),
        @('pixel-su-pagina-qualunque', 'mvb', 'AndAlso KeepStoreMetaPixel.IsPixelPage(path) Then pixelScript', 'Then pixelScript'),
        @('pixel-senza-id', 'mvb', 'If pixelId.Length > 0 AndAlso state = KeepStoreConsent.ConsentState.Accepted', 'If state = KeepStoreConsent.ConsentState.Accepted'),
        @('pixel-senza-bit-csp', 'mvb', 'If pixelScript.Length > 0 Then flags = flags Or KeepStoreContentSecurityPolicy.FlagMetaPixel', ''),
        @('consenso-letto-senza-id', 'mvb', 'If pixelId.Length > 0 Then state = KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta)', 'state = KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta)'),
        @('banner-sempre-visibile', 'mvb', 'Dim visible As Boolean = (KeepStoreConsent.ReadState(Request, scopes) = KeepStoreConsent.ConsentState.None)', 'Dim visible As Boolean = True'),
        @('banner-visibile-dopo-la-scelta', 'mvb', 'Dim visible As Boolean = (KeepStoreConsent.ReadState(Request, scopes) = KeepStoreConsent.ConsentState.None)', 'Dim visible As Boolean = (KeepStoreConsent.ReadState(Request, scopes) <> KeepStoreConsent.ConsentState.Accepted)'),
        @('banner-solo-per-meta', 'mvb', 'Dim visible As Boolean = (KeepStoreConsent.ReadState(Request, scopes) = KeepStoreConsent.ConsentState.None)', 'Dim visible As Boolean = (KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta) = KeepStoreConsent.ConsentState.None)'),
        @('banner-anche-nel-checkout', 'mvb', 'AndAlso Not KeepStoreConsent.IsBannerExcludedPage(path) AndAlso', 'AndAlso'),
        @('banner-senza-csp', 'mvb', ' AndAlso KeepStoreSecurity.HasContentSecurityPolicy(Response) Then', ' Then'),
        @('banner-senza-ambiti', 'mvb', 'If scopes.Length > 0 AndAlso Not KeepStoreConsent.IsBannerExcludedPage(path)', 'If Not KeepStoreConsent.IsBannerExcludedPage(path)'),
        @('banner-senza-google', 'mvb', 'KeepStoreConsent.ScopesFor(pixelId, googleMerchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokPixelId:=tiktokPixelId)', 'KeepStoreConsent.ScopesFor(pixelId, "", False, False, tiktokPixelId:=tiktokPixelId)'),
        @('banner-senza-sondaggio', 'mvb', 'googleMerchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokPixelId:=', 'googleMerchantId, KeepStoreGoogleStoreWidget.IsEnabled(), False, tiktokPixelId:='),
        @('widget-senza-consenso', 'mvb', ('            If KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeWidget) <> KeepStoreConsent.ConsentState.Accepted Then Return String.Empty'+[char]10), ''),
        @('widget-con-il-consenso-di-meta', 'mvb', 'KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeWidget) <> KeepStoreConsent.ConsentState.Accepted Then Return', 'KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta) <> KeepStoreConsent.ConsentState.Accepted Then Return'),
        @('sondaggio-senza-consenso', 'mvb', ' AndAlso KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeSurvey) = KeepStoreConsent.ConsentState.Accepted Then', ' Then'),
        @('sondaggio-con-il-consenso-di-meta', 'mvb', 'KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeSurvey) = KeepStoreConsent.ConsentState.Accepted Then', 'KeepStoreConsent.ReadState(Request, KeepStoreConsent.ScopeMeta) = KeepStoreConsent.ConsentState.Accepted Then'),
        @('sondaggio-senza-interruttore', 'mvb', 'AndAlso KeepStoreGoogleCustomerReviews.IsEnabled() AndAlso KeepStoreGoogleCustomerReviews.IsSurveyPage(path)', 'AndAlso KeepStoreGoogleCustomerReviews.IsSurveyPage(path)'),
        @('sondaggio-su-ogni-pagina', 'mvb', 'AndAlso KeepStoreGoogleCustomerReviews.IsSurveyPage(path) AndAlso', 'AndAlso'),
        @('sondaggio-senza-risposta-finale', 'mvb', ('Then Return String.Empty'+[char]10+'            If Not IsFinalGetResponse() Then Return String.Empty'+[char]10+'            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)'+[char]10+'            If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty'+[char]10+'            Return KeepStoreGoogleStoreWidgetData'), ('Then Return String.Empty'+[char]10+'            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)'+[char]10+'            If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty'+[char]10+'            Return KeepStoreGoogleStoreWidgetData')),
        @('sondaggio-azienda-ignorata', 'mvb', 'If survey IsNot Nothing AndAlso survey.CompanyId <> HostCompanyIdForThisRequest() Then survey = Nothing', ''),
        @('sondaggio-pagina-sbagliata', 'mvb', 'survey = KeepStoreGoogleCustomerReviews.TakeSurvey(Context.Items, path)', 'survey = KeepStoreGoogleCustomerReviews.TakeSurvey(Context.Items, "~/ordine.aspx")'),
        @('sondaggio-senza-bit-csp', 'mvb', 'If surveyScript.Length > 0 Then flags = flags Or KeepStoreContentSecurityPolicy.FlagGoogleSurvey', ''),
        @('sondaggio-senza-snippet-nella-pagina', 'mvb', '            litGoogleSurvey.Text = surveyScript', ''),
        @('sondaggio-senza-consumo', 'mvb', 'If survey IsNot Nothing AndAlso surveyScript.Length > 0 Then KeepStoreGoogleCustomerReviews.ClearPending(Context.Session, survey.CompanyId, survey.UtentiId, survey.DocumentId)', ''),
        @('sondaggio-consumo-anche-senza-snippet', 'mvb', 'If survey IsNot Nothing AndAlso surveyScript.Length > 0 Then KeepStoreGoogleCustomerReviews.ClearPending(', 'If survey IsNot Nothing Then KeepStoreGoogleCustomerReviews.ClearPending('),
        @('sondaggio-consumo-prima-del-gate', 'mvb', '            Dim flags As Integer = 0', ('            KeepStoreGoogleCustomerReviews.ClearPending(Context.Session, 0, 0, 0)'+[char]10+'            Dim flags As Integer = 0')),
        @('sondaggio-segnaposto-nella-testa', 'mas', ('<asp:Literal ID="litGoogleSurvey" runat="server" EnableViewState="False" />'+[char]10+'</body>'), ('</body>')),
        @('sondaggio-con-viewstate', 'mas', '<asp:Literal ID="litGoogleSurvey" runat="server" EnableViewState="False" />', '<asp:Literal ID="litGoogleSurvey" runat="server" />'),
        @('pagina-allarga-la-csp-da-sola', 'sec', '    Public Function HasContentSecurityPolicy(resp As HttpResponse) As Boolean', ('    Public Sub AllowGoogleCustomerReviews(resp As HttpResponse)'+[char]10+'    End Sub'+[char]10+'    Public Function HasContentSecurityPolicy(resp As HttpResponse) As Boolean')),
        @('popup-facebook-sotto-il-banner', 'mvb', 'If PopUpfacebook IsNot Nothing Then PopUpfacebook.Visible = False', ''),
        @('banner-senza-classe-del-corpo', 'mvb', 'PageBody.Attributes("class") = (Convert.ToString(PageBody.Attributes("class")) & " " & KeepStoreConsent.BodyClass).Trim()', ''),
        @('ritorno-non-validato', 'mvb', 'KeepStoreConsent.SafeReturnPath(Request.RawUrl)', 'Request.RawUrl'),
        @('pixel-senza-interruttore', 'mvb', 'If Not KeepStoreMetaPixel.IsEnabled() Then Return String.Empty', ''),
        @('pixel-senza-risposta-finale', 'mvb', ('If Not IsFinalGetResponse() Then Return String.Empty'+[char]10+'            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)'+[char]10+'            If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty'+[char]10+'            Return KeepStoreMetaPixelData'), ('Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)'+[char]10+'            If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty'+[char]10+'            Return KeepStoreMetaPixelData')),
        @('pixel-con-viewstate', 'mas', '<asp:Literal ID="litMetaPixel" runat="server" EnableViewState="False" />', '<asp:Literal ID="litMetaPixel" runat="server" />'),
        @('banner-con-viewstate', 'mas', '<asp:Literal ID="litConsentBanner" runat="server" EnableViewState="False" />', '<asp:Literal ID="litConsentBanner" runat="server" />'),
        @('banner-dentro-il-modulo', 'mas', ('<asp:Literal ID="litConsentBanner" runat="server" EnableViewState="False" />'+[char]10+'<form id="form1" runat="server">'), ('<form id="form1" runat="server">'+[char]10+'<asp:Literal ID="litConsentBanner" runat="server" EnableViewState="False" />')),
        @('gestisci-cookie-visibile-sempre', 'footvb', 'phConsentManage.Visible = href.Length > 0', 'phConsentManage.Visible = True'),
        @('gestisci-cookie-visibile-di-partenza', 'foot', '<asp:PlaceHolder ID="phConsentManage" runat="server" Visible="false">', '<asp:PlaceHolder ID="phConsentManage" runat="server">'),
        @('link-gestione-fuori-dal-banner', 'mvb', ('                Context.Items(KeepStoreConsent.ManageHrefItemKey) = KeepStoreConsent.ManageHref(ResolveUrl("~/consent.aspx"), returnPath)'+[char]10), ''),
        @('caselle-senza-scelta-registrata', 'mvb', 'scopes, KeepStoreConsent.ReadAcceptedScopes(Request), False)', 'scopes, "", False)'),
        @('banner-stampato', 'css', ('  .ks-consent,'+[char]10+'  .ks-consent-manage {'+[char]10+'    display: none !important;'), ('  .ks-consent-none,'+[char]10+'  .ks-consent-manage-none {'+[char]10+'    display: none !important;')),
        @('pulsanti-bassi', 'css', ('min-height: 44px;'+[char]10+'  padding: 10px 16px;'), ('min-height: 30px;'+[char]10+'  padding: 10px 16px;')),
        @('foglio-telefono-alto', 'css', 'max-height: 40vh;', 'max-height: 80vh;'),
        @('banner-con-rete', 'js', '    var title = document.getElementById(''ks-consent-title'');', ('    var title = document.getElementById(''ks-consent-title'');'+[char]10+'    fetch(''/x'');')),
        @('pagina-dalla-cache-non-ricaricata', 'js', 'if (event && event.persisted) { window.location.reload(); }', ''),
        @('endpoint-indicizzabile', 'host', '"catalog_cart_async.aspx", "consent.aspx",', '"catalog_cart_async.aspx",'),
        @('vc-senza-arrotondamento', 'px', 'Dim rounded As Decimal = Math.Round(grossPrice, 2, MidpointRounding.AwayFromZero)', 'Dim rounded As Decimal = grossPrice'),
        @('vc-arrotondamento-al-pari', 'px', 'Math.Round(grossPrice, 2, MidpointRounding.AwayFromZero)', 'Math.Round(grossPrice, 2, MidpointRounding.ToEven)'),
        @('vc-arrotondamento-per-difetto', 'px', 'Math.Round(grossPrice, 2, MidpointRounding.AwayFromZero)', 'Math.Truncate(grossPrice * 100D) / 100D'),
        @('vc-prezzo-zero-ammesso', 'px', 'If rounded <= 0D OrElse rounded >= ViewContentMaxExclusive Then Return String.Empty', 'If rounded < 0D OrElse rounded >= ViewContentMaxExclusive Then Return String.Empty'),
        @('vc-un-milione-ammesso', 'px', 'rounded >= ViewContentMaxExclusive', 'rounded > ViewContentMaxExclusive'),
        @('vc-limite-troppo-alto', 'px', 'ViewContentMaxExclusive As Decimal = 1000000D', 'ViewContentMaxExclusive As Decimal = 10000000D'),
        @('vc-id-zero-ammesso', 'px', 'If articleId <= 0 Then Return String.Empty', ''),
        @('vc-cultura-del-server', 'px', 'rounded.ToString("0.00", CultureInfo.InvariantCulture)', 'rounded.ToString("0.00")'),
        @('vc-id-con-cultura-del-server', 'px', 'articleId.ToString(CultureInfo.InvariantCulture) & "''],content_type', 'articleId.ToString("N0") & "''],content_type'),
        @('vc-valore-tra-apici', 'px', ',value:" & rounded.ToString("0.00", CultureInfo.InvariantCulture) & ",currency', ',value:''" & rounded.ToString("0.00", CultureInfo.InvariantCulture) & "'',currency'),
        @('vc-valuta-diversa', 'px', ',currency:''EUR''});"', ',currency:''USD''});"'),
        @('vc-tipo-diverso', 'px', 'content_type:''product''', 'content_type:''product_group'''),
        @('vc-id-come-numero', 'px', 'content_ids:[''" & articleId.ToString(CultureInfo.InvariantCulture) & "'']', 'content_ids:[" & articleId.ToString(CultureInfo.InvariantCulture) & "]'),
        @('vc-pagina-qualunque', 'px', 'If Not String.Equals(appRelativeVirtualPath, ProductPage, StringComparison.OrdinalIgnoreCase) Then Return String.Empty', ''),
        @('vc-pagina-con-prefisso', 'px', 'If Not String.Equals(appRelativeVirtualPath, ProductPage, StringComparison.OrdinalIgnoreCase) Then Return String.Empty', 'If Not appRelativeVirtualPath.StartsWith("~/art", StringComparison.OrdinalIgnoreCase) Then Return String.Empty'),
        @('vc-tipo-del-deposito-non-controllato', 'px', 'Dim data As ViewContentData = TryCast(items(ViewContentItemsKey), ViewContentData)', 'Dim data As ViewContentData = CType(items(ViewContentItemsKey), ViewContentData)'),
        @('vc-deposito-senza-controllo', 'px', 'If BuildViewContentCall(articleId, grossPrice).Length = 0 Then Return', ''),
        @('vc-prima-del-pageview', 'px', ('        sb.AppendLine("fbq(''track'',''PageView'');")'+[char]10+'        If Not String.IsNullOrEmpty(extraCalls) AndAlso extraCalls.StartsWith(ViewContentPrefix, StringComparison.Ordinal) Then sb.AppendLine(extraCalls)'), ('        If Not String.IsNullOrEmpty(extraCalls) AndAlso extraCalls.StartsWith(ViewContentPrefix, StringComparison.Ordinal) Then sb.AppendLine(extraCalls)'+[char]10+'        sb.AppendLine("fbq(''track'',''PageView'');")')),
        @('vc-evento-qualunque-nello-snippet', 'px', ' AndAlso extraCalls.StartsWith(ViewContentPrefix, StringComparison.Ordinal) Then sb.AppendLine(extraCalls)', ' Then sb.AppendLine(extraCalls)'),
        @('vc-snippet-senza-evento', 'px', 'Then sb.AppendLine(extraCalls)', 'Then sb.Append("")'),
        @('vc-master-senza-evento', 'mvb', 'BuildPixelScript(pixelId, KeepStoreMetaPixel.TakeViewContentCall(Context.Items, path))', 'BuildPixelScript(pixelId)'),
        @('vc-master-pagina-sbagliata', 'mvb', 'TakeViewContentCall(Context.Items, path)', 'TakeViewContentCall(Context.Items, "~/articolo.aspx")'),
        @('vc-deposito-prima-di-applyseo', 'art', ('        ApplySeo(row)'+[char]10+'        DepositMetaPixelViewContent(row)'), ('        DepositMetaPixelViewContent(row)'+[char]10+'        ApplySeo(row)')),
        @('vc-deposito-doppio', 'art', ('        DepositMetaPixelViewContent(row)'+[char]10+'        BindProductReviews()'), ('        DepositMetaPixelViewContent(row)'+[char]10+'        DepositMetaPixelViewContent(row)'+[char]10+'        BindProductReviews()')),
        @('vc-deposito-senza-interruttore', 'art', 'If Not KeepStoreMetaPixel.IsEnabled() AndAlso Not KeepStoreTikTokPixel.IsEnabled() Then Return', ''),
        @('vc-deposito-senza-tenant', 'art', 'If tenant Is Nothing Then Return'+[char]10+'            Dim publicPromotion', 'Dim publicPromotion'),
        @('vc-deposito-anche-con-errore', 'art', 'publicPromotion.Status <> ProductPromotionEligibilityLoadStatus.Success', 'False'),
        @('vc-deposito-prezzo-dell-account', 'art', 'publicPromotion.EffectivePriceGross)'+[char]10+'        Catch', 'ResolveEffectiveProductGross(row).GetValueOrDefault(0D))'+[char]10+'        Catch'),
        @('vc-getter-senza-cache', 'art', 'If _publicPromotionResolved Then Return _publicPromotion', ''),
        @('vc-getter-mai-segnato', 'art', '        _publicPromotionResolved = True', ''),
        @('vc-jsonld-risolve-da-solo', 'art', 'GetPublicPromotionOnce(row, tenant)'+[char]10+'            Dim publicResolved', 'ResolvePublicProductPromotion(row, tenant)'+[char]10+'            Dim publicResolved'),
        @('pu-pagato-ignorato', 'px', 'Return (Not paymentOnline) OrElse paid', 'Return True'),
        @('pu-offline-non-conta', 'px', 'Return (Not paymentOnline) OrElse paid', 'Return paid'),
        @('pu-preventivo-conta', 'px', 'If documentType <> OrderDocumentType Then Return False', ''),
        @('pu-tipo-ordine-diverso', 'px', 'Public Const OrderDocumentType As Integer = 4', 'Public Const OrderDocumentType As Integer = 2'),
        @('pu-pagina-carrello', 'px', '{"~/ordine.aspx", "~/documentidettaglio.aspx"}', '{"~/ordine.aspx", "~/documentidettaglio.aspx", "~/carrello.aspx"}'),
        @('pu-pagina-ordine-col-pageview', 'px', '{"~/default.aspx", "~/articoli.aspx", ProductPage}', '{"~/default.aspx", "~/articoli.aspx", ProductPage, "~/ordine.aspx"}'),
        @('pu-evento-libero-nello-snippet', 'px', ' OrElse Not purchaseCall.StartsWith(PurchasePrefix, StringComparison.Ordinal) Then Return String.Empty', ' Then Return String.Empty'),
        @('pu-snippet-con-pageview', 'px', ('        sb.AppendLine("fbq(''init'',''" & pixelId & "'');")'+[char]10+'        sb.AppendLine(purchaseCall)'), ('        sb.AppendLine("fbq(''init'',''" & pixelId & "'');")'+[char]10+'        sb.AppendLine("fbq(''track'',''PageView'');")'+[char]10+'        sb.AppendLine(purchaseCall)')),
        @('pu-evento-prima-di-init', 'px', ('        sb.AppendLine("fbq(''init'',''" & pixelId & "'');")'+[char]10+'        sb.AppendLine(purchaseCall)'), ('        sb.AppendLine(purchaseCall)'+[char]10+'        sb.AppendLine("fbq(''init'',''" & pixelId & "'');")')),
        @('pu-senza-arrotondamento', 'px', 'Dim rounded As Decimal = Math.Round(total, 2, MidpointRounding.AwayFromZero)', 'Dim rounded As Decimal = total'),
        @('pu-arrotondamento-al-pari', 'px', 'Math.Round(total, 2, MidpointRounding.AwayFromZero)', 'Math.Round(total, 2, MidpointRounding.ToEven)'),
        @('pu-articoli-doppi', 'px', 'If id > 0 AndAlso Not result.Contains(id) Then', 'If id > 0 Then'),
        @('pu-articoli-senza-limite', 'px', 'Private Const MaxPurchaseArticles As Integer = 50', 'Private Const MaxPurchaseArticles As Integer = 500'),
        @('pu-senza-id-evento', 'px', ".Append("",currency:'EUR'},{eventID:'"")", ".Append("",currency:'EUR'},{x:'"")"),
        @('pu-articolo-numero', 'px', 'sb.Append("''").Append(ids(i).ToString(CultureInfo.InvariantCulture)).Append("''")', 'sb.Append(ids(i).ToString(CultureInfo.InvariantCulture))'),
        @('pu-deposito-senza-controllo', 'px', 'If BuildPurchaseCall(data.DocumentId, data.Total, data.ArticleIds).Length = 0 Then Return', ''),
        @('pu-deposito-senza-azienda', 'px', 'If items Is Nothing OrElse data Is Nothing OrElse data.CompanyId <= 0 Then Return', 'If items Is Nothing OrElse data Is Nothing Then Return'),
        @('pu-lettura-su-ogni-pagina', 'px', 'If items Is Nothing OrElse Not IsPurchasePage(appRelativeVirtualPath) Then Return Nothing', 'If items Is Nothing Then Return Nothing'),
        @('pu-master-senza-consenso', 'mvb', 'AndAlso state = KeepStoreConsent.ConsentState.Accepted AndAlso KeepStoreMetaPixel.IsPurchasePage(path) Then', 'AndAlso KeepStoreMetaPixel.IsPurchasePage(path) Then'),
        @('pu-master-azienda-ignorata', 'mvb', ' AndAlso purchase.CompanyId = HostCompanyIdForThisRequest() Then', ' Then'),
        @('pu-master-senza-consumo', 'mvb', 'If purchase IsNot Nothing AndAlso pixelScript.Length > 0 Then KeepStoreMetaPixelPurchase.ClearPending(Context.Session, purchase.CompanyId, purchase.UtentiId, purchase.DocumentId)', ''),
        @('pu-master-consumo-anche-senza-snippet', 'mvb', 'If purchase IsNot Nothing AndAlso pixelScript.Length > 0 Then KeepStoreMetaPixelPurchase.ClearPending(', 'If purchase IsNot Nothing Then KeepStoreMetaPixelPurchase.ClearPending('),
        @('pu-master-consumo-prima-del-gate', 'mvb', ('            Dim flags As Integer = 0'), ('            KeepStoreMetaPixelPurchase.ClearPending(Context.Session, 0, 0, 0)'+[char]10+'            Dim flags As Integer = 0')),
        @('pu-master-azienda-del-documento-per-evento', 'mvb', 'purchase = KeepStoreMetaPixel.TakePurchase(Context.Items, path)', 'purchase = KeepStoreMetaPixel.TakePurchase(Context.Items, "~/ordine.aspx")'),
        @('pu-marcatore-senza-interruttore', 'pp', ('            If Not KeepStoreMetaPixel.IsEnabled() Then Return'+[char]10+'            Dim key'), ('            Dim key')),
        @('pu-carico-senza-marcatore', 'pp', 'If Not IsPending(session, companyId, utentiId, documentId) Then Return Nothing', ''),
        @('pu-carico-senza-pagamento', 'pp', 'If Not KeepStoreMetaPixel.IsPurchaseAllowed(documentType, online, paid) Then Return Nothing', ''),
        @('pu-carico-senza-utente', 'pp', 'WHERE d.id=?id AND d.UtentiId=?uid AND d.AziendeId=?aziendaId AND p.id IS NOT NULL LIMIT 1', 'WHERE d.id=?id AND p.id IS NOT NULL LIMIT 1'),
        @('pu-carico-pagamento-orfano', 'pp', ' AND p.id IS NOT NULL LIMIT 1', ' LIMIT 1'),
        @('pu-carico-toglie-righe-spedizione-gratis', 'pp', 'WHERE DocumentiId=?id AND COALESCE(ArticoliId,0)>0 ORDER BY id', 'WHERE DocumentiId=?id AND COALESCE(SpGratis,0)=0 AND COALESCE(ArticoliId,0)>0 ORDER BY id'),
        @('pu-carico-pagato-da-sempre', 'pp', 'paid = (Convert.ToInt32(dr("pagato"), CultureInfo.InvariantCulture) = 1)', 'paid = True'),
        @('pu-carico-consuma', 'pp', '            Return New KeepStoreMetaPixel.PurchaseData(', ('            ClearPending(session, companyId, utentiId, documentId)'+[char]10+'            Return New KeepStoreMetaPixel.PurchaseData(')),
        @('pu-deposito-in-cache', 'pp', '            context.Response.Cache.SetNoStore()', ''),
        @('pu-marcatore-per-un-preventivo', 'ordvb', ("If TipoDoc = KeepStoreMetaPixel.OrderDocumentType Then"+[char]10+"                    KeepStoreMetaPixelPurchase.MarkPending("), ("If True Then"+[char]10+"                    KeepStoreMetaPixelPurchase.MarkPending(")),
        @('pu-ricevuta-senza-deposito', 'ordvb', 'KeepStoreMetaPixelPurchase.TryDeposit(conn, HttpContext.Current, documentId, ownerUtentiId, identity.CompanyId)', ''),
        @('pu-ricevuta-deposito-per-preventivo', 'ordvb', 'If documentType = KeepStoreMetaPixel.OrderDocumentType Then', 'If True Then'),
        @('pu-vecchio-pixel-ritorna', 'ordvb', 'KeepStoreMetaPixelPurchase.TryDeposit(conn, HttpContext.Current,', ('facebook_pixel(""0"")'+[char]10+'            KeepStoreMetaPixelPurchase.TryDeposit(conn, HttpContext.Current,')),
        @('pu-vecchio-pixel-in-aggiungi', 'aggvb', '    Public Sub aggiungiInCarrello()', ('    Public Sub facebook_pixel(ByVal x As String)'+[char]10+'    End Sub'+[char]10+'    Public Sub aggiungiInCarrello()')),
        @('pu-dettaglio-senza-deposito', 'docvb', ('            TryDepositMetaPixelPurchase(_authorizedDocumentId)'+[char]10), ''),
        @('pu-dettaglio-solo-con-payreturn', 'docvb', 'If _authorizedIdentity Is Nothing Then Return', 'If _authorizedIdentity Is Nothing OrElse Request.QueryString("payreturn") <> "ok" Then Return'),
        @('pu-dettaglio-senza-scope', 'docvb', ('        If idDocumento <> _authorizedDocumentId OrElse Not IsAuthorizedDocumentScopeCurrent() Then Return'+[char]10+'        If _authorizedIdentity Is Nothing Then Return'), ('        If _authorizedIdentity Is Nothing Then Return')),
        @('vc-riga-non-riletta-sul-listino-pubblico', 'art', 'If _listino <> tenant.DefaultPriceListId Then', 'If False Then'),
        @('vc-contesto-del-visitatore', 'art', 'ProductPromotionEligibilityResolver.CreateAnonymousContext(', 'ProductPromotionEligibilityResolver.CreateContext(HttpContext.Current, GetCurrentAziendaId(), _listino, '),
        @('vc-quantita-diversa-da-uno', 'art', '_id, GetRowInt(publicRow, "TCid", selectedTcid), 1D,', '_id, GetRowInt(publicRow, "TCid", selectedTcid), 2D,'),
        @('vc-deposito-risolve-da-solo', 'art', 'GetPublicPromotionOnce(row, tenant)'+[char]10+'            If publicPromotion Is Nothing', 'ResolvePublicProductPromotion(row, tenant)'+[char]10+'            If publicPromotion Is Nothing')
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
            if ($file -eq 'csp' -or $file -eq 'con' -or $file -eq 'px') {
                $mr = Run-Unit $cur['csp'] $cur['con'] $cur['px']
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

if ($failures.Count -gt 0) { Write-Host ('META_PIXEL_CONSENT FAIL (' + $failures.Count + ')'); exit 1 }
Write-Host 'META_PIXEL_CONSENT PASS'
