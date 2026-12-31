[CmdletBinding()]
param(
    [string]$RepositoryRoot,
    [switch]$SkipMutations,
    [switch]$PrivateMySql,
    [string[]]$OnlyMutants = @(),
    [string]$MysqlRoot = 'C:\Temp\KeepStoreRegOrderLab-20261025\mysql',
    [string]$Schema = 'keepstore_regorder_lab_20261025',
    [int]$Port = 13317
)

# PAYPAL-PAY-FIRST-PAGES-1A (P3a1 del pay-first): prova politica, contesto di sessione, avvio e ritorno del pagamento PayPal PRIMA dell'ordine.
# Compila TUTTA App_Code con Tools\PayPalPayFirstHarness.vb (PayPal FINTO con stato, nessuna rete) e lo esegue contro il database LAB locale con il connettore
# reale e lo schema reale (tabella paypal_checkout_tentativi gia presente: la crea il test di P2). Poi i controlli sul sorgente delle pagine e i mutanti:
# ogni mutante dichiara ExpectedKill (prefissi del PRIMO controllo che deve cadere); un mutante ucciso da un altro controllo non conta.
# Il LAB e solo locale (127.0.0.1): se manca credenziale o server il test dichiara SKIP (mai PASS). Credenziale solo dal deposito DPAPI, nell'ambiente del
# processo figlio, mai in argv, file o output. Esce con 1 se qualunque controllo cade. Solo ASCII (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$credFile = Join-Path $env:APPDATA 'KeepStore\lab-13317-claude.clixml'
$ca = Join-Path $MysqlRoot 'data\ca.pem'
$labTool = Join-Path $PSScriptRoot 'Invoke-KeepStoreLabSql.ps1'
$vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\vbc.exe'
if (-not (Test-Path -LiteralPath $vbc)) { $vbc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\vbc.exe' }

foreach ($needed in @($credFile, $ca, $labTool, $vbc)) {
    if (-not (Test-Path -LiteralPath $needed)) { Write-Output ('SKIP: LAB non disponibile, manca un prerequisito locale (' + (Split-Path -Leaf $needed) + ')'); exit 0 }
}
$reachable = $false
try {
    $tcp = New-Object Net.Sockets.TcpClient
    $async = $tcp.BeginConnect('127.0.0.1', $Port, $null, $null)
    $reachable = $async.AsyncWaitHandle.WaitOne(1500) -and $tcp.Connected
    $tcp.Close()
} catch { $reachable = $false }
if (-not $reachable) { Write-Output 'SKIP: LAB non raggiungibile su 127.0.0.1 (avviarlo con la procedura standard)'; exit 0 }

function Invoke-Lab([string]$Sql) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('ks-paypal-payfirst-' + [Guid]::NewGuid().ToString('N') + '.sql')
    [IO.File]::WriteAllText($tmp, $Sql, (New-Object Text.UTF8Encoding($false)))
    try { return ((& powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File $labTool -SqlFile $tmp 2>&1) -join "`n") } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}

$identity = Invoke-Lab "SELECT @@server_uuid AS u, DATABASE() AS d, (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='paypal_checkout_tentativi') AS tent;"
$row = @(($identity -split "`r?`n") | Where-Object { $_ -match '^[0-9a-f]{8}-[0-9a-f]{4}-' } | Select-Object -First 1)
if ($row.Count -eq 0) { Write-Output 'LAB_PREFLIGHT_UNREADABLE: nessuna scrittura eseguita'; exit 1 }
$cells = $row[0].Split("`t")
if ($cells.Count -lt 3 -or $cells[0] -ne '1167ebae-d0c0-11f1-b348-9c7bef540c10' -or $cells[1] -ne $Schema) { Write-Output 'LAB_IDENTITY_MISMATCH: nessuna scrittura eseguita'; exit 1 }
if ($cells[2] -ne '1') { Write-Output 'SKIP: manca la tabella paypal_checkout_tentativi sul LAB (la crea Test-PayPalAttemptRepositoryRealSchema.ps1)'; exit 0 }

# --- controlli sul sorgente (glue delle pagine, ordine.aspx, inerzia del flag 1) ---
$overall = 0
function Test-Source([string]$Name, [bool]$Ok) { if ($Ok) { Write-Output ('PASS ' + $Name) } else { Write-Output ('FAIL ' + $Name); $script:overall = 1 } }

function Get-SourceChecks([string]$pf, [string]$ret, [string]$pay, [string]$ord, [string]$wh = '', [string]$st = '', [string]$hostPolicy = '', [string]$returnPolicy = '', [string]$snd = '') {
    $list = New-Object System.Collections.ArrayList
    $lockStart = $ord.IndexOf('SyncLock Semaforo', [StringComparison]::Ordinal)
    $lockEnd = $ord.LastIndexOf('End SyncLock', [StringComparison]::Ordinal)
    $inLock = ''
    if ($lockStart -ge 0 -and $lockEnd -gt $lockStart) { $inLock = $ord.Substring($lockStart, $lockEnd - $lockStart) }
    $iRet = $ret.IndexOf('PayPalPayFirstGlue.RunReturn', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G01 paypalreturn: il ramo bozza precede il percorso del documento e usa RunReturn'; Ok = (($iRet -gt 0) -and ($iRet -lt $ret.IndexOf('QueryInt("id")', [StringComparison]::Ordinal))) })
    [void]$list.Add(@{ Name = 'G02 paypalreturn: il ramo bozza si attiva solo con il parametro k'; Ok = ($ret -match 'QueryText\(Request\.QueryString, "k"\)') })
    [void]$list.Add(@{ Name = 'G03 paypalpay: nessuna regola nella pagina, solo RunStart'; Ok = (($pay -match 'PayPalPayFirstGlue\.RunStart') -and ($pay -notmatch 'CreateAuthorizeOrder|AuthorizeOrder|VoidAuthorization|CaptureAuthorization')) })
    [void]$list.Add(@{ Name = 'G04 il percorso di sempre resta: avvio PayPal sul documento e stato di pagamento iniziale'; Ok = (($ord.Contains('PayPalWebLaunchContext.Issue(HttpContext.Current, id, orderIdentity, checkoutRequestId)')) -and ($ord.Contains('/paypalcheckout.aspx?id=')) -and ($ord.Contains('InitializeWebPaymentStatus(conn, trns, id, PagamentoOnLine, ConfermaOrdinePrimaPagamento, PermettiPagamentoSuccessivo)')) -and ($ord.Contains('PayPalPaymentState.MarkPending(id, "PayPal: in attesa di avvio pagamento", conn, trns)'))) })
    [void]$list.Add(@{ Name = 'G05 il servizio di avvio e ritorno non incassa'; Ok = (($pf -notmatch 'CaptureAuthorization') -and ($pf -notmatch 'CaptureOrder')) })
    [void]$list.Add(@{ Name = 'G06 l''annullo del servizio passa solo da RecordVoidingUnbound e da nessun RecordVoiding generico'; Ok = (($pf -match 'RecordVoidingUnbound') -and ($pf -notmatch 'RecordVoiding\(')) })
    [void]$list.Add(@{ Name = 'G07 il contesto non legge mai la querystring e il servizio non usa pp=1'; Ok = (($pf -notmatch 'Request\.QueryString') -and ($pf -notmatch '"pp"')) })
    $iApplies = $ord.IndexOf('PayPalPayFirstPolicy.Applies(', [StringComparison]::Ordinal)
    $iRoute = $ord.IndexOf('If Not RoutePayFirst(orderIdentity', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G08 il gate (Applies e instradamento) sta PRIMA del lock applicativo'; Ok = (($lockStart -gt 0) -and ($iApplies -gt 0) -and ($iApplies -lt $lockStart) -and ($iRoute -gt 0) -and ($iRoute -lt $lockStart)) })
    [void]$list.Add(@{ Name = 'G09 nessuna chiamata a PayPal ne instradamento dentro il lock applicativo'; Ok = (($inLock.Length -gt 0) -and ($inLock -notmatch 'PayPalPayFirstService|PayPalPayFirstFinishService|PayPalOrdersV2Client|CaptureAuthorization|VoidAuthorization|AuthorizeOrder|GetOrder\(|RoutePayFirst\(|StartPayFirst\(|HandlePayFirstFinishGet')) })
    $iBegin = $ord.IndexOf('BeginTransaction(IsolationLevel.Serializable)', [StringComparison]::Ordinal)
    $iLockDoc = $ord.IndexOf('PayPalPaymentAttempts.LockForDocument(', [StringComparison]::Ordinal)
    $iFp = if ($iBegin -ge 0) { $ord.IndexOf('OrderDurableIdempotencyService.ComputeCartFingerprint(', $iBegin, [StringComparison]::Ordinal) } else { -1 }
    [void]$list.Add(@{ Name = 'G10 LockForDocument e il primo comando della transazione (prima di fingerprint, claim e documento)'; Ok = (($iBegin -gt 0) -and ($iLockDoc -gt $iBegin) -and ($iFp -gt $iLockDoc)) })
    $iDoc = $ord.IndexOf('"Carrello_Documento"', [StringComparison]::Ordinal)
    $iSet = $ord.IndexOf('SetPayFirstDocumentStatus(conn, trns, id)', [StringComparison]::Ordinal)
    $iBind = $ord.IndexOf('If Not PayPalPaymentAttempts.BindDocument(', [StringComparison]::Ordinal)
    $iIns = $ord.IndexOf('PayPalCheckoutRepository.InsertAuthorizedTransaction(conn, trns, id, payAttempt)', [StringComparison]::Ordinal)
    $iCommit = if ($iIns -ge 0) { $ord.IndexOf('trns.Commit()', $iIns, [StringComparison]::Ordinal) } else { -1 }
    [void]$list.Add(@{ Name = 'G11 stato, legame con il tentativo e riga PayPal nella transazione, dopo il documento e prima del commit'; Ok = (($iDoc -gt 0) -and ($iSet -gt $iDoc) -and ($iBind -gt $iSet) -and ($iIns -gt $iBind) -and ($iCommit -gt $iIns)) })
    $emailOk = ($ord -match "(?s)If payFirst Then\s*'[^\r\n]*\r?\n\s*CheckoutFailureRecoveryService\.TracePhase\([^)]*deferred-until-paid[^)]*\)\s*ElseIf") -and ($ord -notmatch 'SendPayFirstOrderEmail|ClaimOrderEmail') -and $snd.Contains('OrElse doc.Pagato <> 1 Then Return False') -and $snd.Contains('Not PayPalPaymentAttempts.IsOrderEmailDue(attempt) Then Return False')
    [void]$list.Add(@{ Name = 'G12 l''e-mail dell''ordine parte solo dopo l''incasso COMPLETED e la invia il server'; Ok = $emailOk })
    $iFinishFn = $ord.IndexOf('Private Sub HandlePayFirstFinishGet', [StringComparison]::Ordinal)
    $finishRegion = ''
    if ($iFinishFn -ge 0) { $iNext = $ord.IndexOf('Private Sub RedirectToPayFirstDocument', $iFinishFn, [StringComparison]::Ordinal); if ($iNext -gt $iFinishFn) { $finishRegion = $ord.Substring($iFinishFn, $iNext - $iFinishFn) } }
    [void]$list.Add(@{ Name = 'G13 il vecchio pixel non esiste piu e nel pay-first il checkout scrive solo il marcatore di Purchase (l''evento parte alla ricevuta, solo a incasso Pagato=1)'; Ok = (($ord -notmatch 'facebook_pixel|fbq\(|ks_fb_pixel') -and ($ord.Contains('KeepStoreMetaPixelPurchase.MarkPending(Me.Session, orderIdentity.CompanyId, orderIdentity.UtentiId, id)')) -and ($finishRegion.Length -gt 0) -and ($finishRegion -notmatch 'facebook_pixel|fbq\(|MarkPending')) })
    [void]$list.Add(@{ Name = 'G14 ordine.aspx annulla un''autorizzazione solo con il servizio (una volta, a fine richiesta) e mai con RecordVoiding generico'; Ok = (($ord -notmatch 'RecordVoiding(?!Unbound)') -and (([regex]::Matches($ord, 'VoidAuthorized\(')).Count -eq 1)) })
    [void]$list.Add(@{ Name = 'G15 nessun parametro della richiesta decide il pay-first (niente pp=1)'; Ok = ($ord -notmatch '"pp"') })
    $c1 = ([regex]::Matches($ord, 'RedirectToOrderConfirmation\(checkoutRequestId, orderIdentity\)')).Count
    $c2 = ([regex]::Matches($ord, 'RedirectAfterCommit\(checkoutRequestId, orderIdentity, payFirst\)')).Count
    [void]$list.Add(@{ Name = 'G16 i rinvii dopo il commit riprendono l''incasso (replay, riconciliazione, effetti) e non la sola conferma'; Ok = (($c1 -eq 1) -and ($c2 -eq 4)) })
    [void]$list.Add(@{ Name = 'G17 il flag 1 resta sul percorso di sempre (stato di pagamento iniziale nel ramo Else)'; Ok = ($ord -match "(?s)Else\s*InitializeWebPaymentStatus\(conn, trns, id, PagamentoOnLine, ConfermaOrdinePrimaPagamento, PermettiPagamentoSuccessivo\)") })
    [void]$list.Add(@{ Name = 'G18 coupon escluso con la stessa regola del codice esistente'; Ok = ($ord.Contains('PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo")), GetSessionInt("Coupon_idArticolo", 0))')) })
    $iPf = $ord.IndexOf('HandlePayFirstFinishGet(orderIdentity)', [StringComparison]::Ordinal)
    $iConf = $ord.IndexOf('HandleOrderConfirmationGet(orderIdentity)', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G19 la ripresa pf e agganciata prima della conferma ed e solo GET'; Ok = (($iPf -gt 0) -and ($iConf -gt $iPf) -and ($finishRegion -match 'Request\.HttpMethod, "GET"')) })
    [void]$list.Add(@{ Name = 'G20 una sola chiamata al servizio di incasso, nella ripresa'; Ok = ((([regex]::Matches($ord, 'PayPalPayFirstFinishService\.Run\(')).Count -eq 1) -and ($finishRegion -match 'PayPalPayFirstFinishService\.Run\(')) })
    [void]$list.Add(@{ Name = 'G21 il glue riprende l''incasso con il token del tentativo'; Ok = (($pf -match 'PayPalPayFirstToken\.Create\(result\.AttemptKey, owner\)') -and ($pf -match 'Case PayFirstOutcome\.Finish, PayFirstOutcome\.Confirmation')) })
    # PAYPAL-WEBHOOK-DB-ERROR-1A: la lettura distingue l'errore del database (503) dall'assenza del tentativo.
    $iAtt = $wh.IndexOf('If Not PayPalPaymentAttempts.TryLoadForSystemByOrderId(orderId, payFirstAttempt) Then Finish(503, "LOOKUP_UNAVAILABLE") : Return', [StringComparison]::Ordinal)
    $iUnk = $wh.IndexOf('UNKNOWN_TRANSACTION', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G22 webhook: il tentativo si cerca PRIMA di dichiarare l''ordine sconosciuto'; Ok = (($iAtt -gt 0) -and ($iUnk -gt $iAtt) -and $wh.Contains('If Not hasTransaction AndAlso payFirstAttempt Is Nothing Then Finish(202')) })
    $iAuth = $wh.IndexOf('If eventType.StartsWith("PAYMENT.AUTHORIZATION.", StringComparison.Ordinal) Then', [StringComparison]::Ordinal)
    $iSnap = $wh.IndexOf('Dim snapshot As PayPalOrderSnapshot = BuildSnapshot(resource, orderId, captureId, eventType)', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G23 webhook: gli eventi di autorizzazione non arrivano mai al percorso di sempre (che li scambierebbe per un incasso rifiutato)'; Ok = (($iAuth -gt 0) -and ($iSnap -gt $iAuth)) })
    # PAYPAL-WEBHOOK-DB-ERROR-1A: il tentativo e quello letto all'ingresso, senza una seconda lettura che possa fallire.
    $iGuard = $wh.IndexOf('If payFirstAttempt IsNot Nothing Then Finish(200, "OK") : Return', [StringComparison]::Ordinal)
    if ($wh.Contains('LoadForSystemByOrderId(tx.PayPalOrderId)')) { $iGuard = -1 }
    $iCap = $wh.IndexOf('client.CaptureOrderVerified(', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G24 webhook: un ordine PayPal con tentativo non passa mai dalla capture dell''ordine'; Ok = (($iGuard -gt 0) -and ($iCap -gt $iGuard)) })
    $iApply = $wh.LastIndexOf('PayPalCheckoutRepository.ApplyAuthoritativeState(tx, authoritative, eventId)', [StringComparison]::Ordinal)
    $iSync = $wh.IndexOf('PayPalPayFirstRecovery.SyncAfterCaptureEvent(orderId, authoritative.CaptureId, authoritative.CaptureStatus)', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G25 webhook: dopo l''aggiornamento del documento il tentativo si allinea'; Ok = (($iApply -gt 0) -and ($iSync -gt $iApply)) })
    [void]$list.Add(@{ Name = 'G26 webhook: eventi supportati anche AUTHORIZATION.VOIDED, AUTHORIZATION.CREATED e CAPTURE.DECLINED'; Ok = ($wh.Contains('eventType = "PAYMENT.AUTHORIZATION.VOIDED"') -and $wh.Contains('eventType = "PAYMENT.AUTHORIZATION.CREATED"') -and $wh.Contains('eventType = "PAYMENT.CAPTURE.DECLINED"')) })
    $iRecheck = $st.IndexOf('PayPalPayFirstRecovery.RecheckDocument(', [StringComparison]::Ordinal)
    $iLegacyTx = $st.IndexOf('PayPalCheckoutRepository.LoadTransactionForDocument(documentId)', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G27 ricontrollo: un ordine pay-first si riprende dal tentativo prima del percorso di sempre'; Ok = (($iRecheck -gt 0) -and ($iLegacyTx -gt $iRecheck)) })
    [void]$list.Add(@{ Name = 'G28 paypalpay.aspx e tra le pagine non indicizzabili e non e mai un ritorno dopo il login'; Ok = ($hostPolicy.Contains('"paypalpay.aspx"') -and $returnPolicy.Contains('"paypalpay.aspx"')) })
    $iSweep = $pf.IndexOf('PayPalPayFirstRecovery.SweepOwner(', [StringComparison]::Ordinal)
    $iStart = $pf.IndexOf('PayPalPayFirstService.Start(payCtx', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G29 le autorizzazioni abbandonate dello stesso cliente si liberano prima di aprire un nuovo pagamento'; Ok = (($iSweep -gt 0) -and ($iStart -gt $iSweep)) })
    # PAYPAL-VOID-ON-STOCK-1A: giacenza rifiutata dopo l'autorizzazione.
    $mark = 'MarkPayFirstVoidAfterStock(payFirst, rollbackSucceeded, orderIdentity)'
    $markCount = ([regex]::Matches($ord, [regex]::Escape($mark))).Count
    $okBranches = ($markCount -eq 2)
    foreach ($m in [regex]::Matches($ord, [regex]::Escape($mark))) {
        $tail = $ord.Substring($m.Index, [Math]::Min(420, $ord.Length - $m.Index))
        if (-not ($tail.Contains('PayFirstStockNote(payFirst)') -and ($tail.IndexOf('RedirectToStockFailure(checkoutRequestId)', [StringComparison]::Ordinal) -gt $tail.IndexOf('StoreInventoryFailure(', [StringComparison]::Ordinal)))) { $okBranches = $false }
    }
    [void]$list.Add(@{ Name = 'G30 giacenza rifiutata: entrambi i rami segnano l''annullo e avvisano il cliente prima del redirect'; Ok = $okBranches })
    $iHandler = $ord.IndexOf('Handles Me.Unload', [StringComparison]::Ordinal)
    $iVoid = $ord.IndexOf('PayPalPayFirstService.VoidAuthorized(', [StringComparison]::Ordinal)
    $voidCount = ([regex]::Matches($ord, 'VoidAuthorized\(')).Count
    $iLoad = $ord.IndexOf('PayPalPaymentAttempts.LoadForOwner(key, payFirstVoidCompanyId, payFirstVoidLoginId)', [StringComparison]::Ordinal)
    $guard = ($iHandler -gt 0) -and $ord.Contains('attempt.DocumentiId > 0 OrElse attempt.Stato <> PayPalPaymentAttemptStates.Authorized')
    [void]$list.Add(@{ Name = 'G31 l''annullo avviene solo a fine richiesta sul tentativo ESATTO ancora AUTHORIZED e senza documento'; Ok = (($voidCount -eq 1) -and ($iHandler -gt 0) -and ($iLoad -gt $iHandler) -and ($iVoid -gt $iLoad) -and $guard) })
    $iLockStart = $ord.IndexOf('SyncLock Semaforo', [StringComparison]::Ordinal)
    $iLockEnd = $ord.IndexOf('End SyncLock', $iLockStart + 1, [StringComparison]::Ordinal)
    $inLock = if (($iLockStart -gt 0) -and ($iLockEnd -gt $iLockStart)) { $ord.Substring($iLockStart, $iLockEnd - $iLockStart) } else { 'X' }
    [void]$list.Add(@{ Name = 'G32 nessuna chiamata PayPal di annullo dentro il lock applicativo'; Ok = (-not $inLock.Contains('VoidAuthorized(') -and -not $inLock.Contains('PayPalOrdersV2Client(')) })
    $iRetired = $ord.IndexOf('If CheckoutFailureRecoveryService.IsRetiredRequest(HttpContext.Current, checkoutRequestId) Then', [StringComparison]::Ordinal)
    $iRoute = $ord.IndexOf('If Not RoutePayFirst(orderIdentity', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G33 una richiesta ritirata non apre un nuovo pagamento PayPal (il controllo precede l''instradamento)'; Ok = (($iRetired -gt 0) -and ($iRoute -gt $iRetired)) })
    # PAYPAL-PAYFIRST-EMAIL-SERVER-1A: la e-mail la invia il server; la pagina chiede solo l'invio, prima del rinvio alla conferma, nei due punti.
    $send = 'PayPalPayFirstOrderEmail.TrySend(attempt.DocumentiId)'
    $routeAt = $finishRegion.IndexOf('If PayPalPayFirstPolicy.RouteFor(attempt) = PayFirstRoute.Confirmation Then', [StringComparison]::Ordinal)
    $runAt = $finishRegion.IndexOf('PayPalPayFirstFinishService.Run(', [StringComparison]::Ordinal)
    $backSend = $finishRegion.IndexOf($send, [StringComparison]::Ordinal)
    $backRedirect = $finishRegion.IndexOf('RedirectToOrderConfirmation(attempt.DraftRequestId, identity)', [StringComparison]::Ordinal)
    $lateTest = $finishRegion.IndexOf('PayPalPayFirstPolicy.RouteFor(PayPalPaymentAttempts.LoadForOwner(attemptKey, identity.CompanyId, identity.LoginId)) = PayFirstRoute.Confirmation Then', [StringComparison]::Ordinal)
    $lateSend = $finishRegion.LastIndexOf($send, [StringComparison]::Ordinal)
    $lateRedirect = $finishRegion.LastIndexOf('RedirectToOrderConfirmation(attempt.DraftRequestId, identity)', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G34 ritorno gia concluso: richiesta di invio prima del rinvio alla conferma'; Ok = (($routeAt -gt 0) -and ($backSend -gt $routeAt) -and ($backRedirect -gt $backSend) -and ($backRedirect -lt $runAt)) })
    [void]$list.Add(@{ Name = 'G35 webhook durante la conclusione: esito riletto, richiesta di invio prima del rinvio'; Ok = (($runAt -gt 0) -and ($lateTest -gt $runAt) -and ($lateSend -gt $lateTest) -and ($lateRedirect -gt $lateSend) -and $finishRegion.Contains('If outcome.Outcome = PayFirstFinishOutcome.Completed OrElse')) })
    $iBuild = $snd.IndexOf('OrderConfirmationEmail.Build(', [StringComparison]::Ordinal)
    $iClaim = $snd.IndexOf('If Not PayPalPaymentAttempts.ClaimOrderEmail(attempt.Id, attempt.AziendeId) Then Return False', [StringComparison]::Ordinal)
    $iDeliver = $snd.IndexOf('New TenantEmailDeliveryService().Deliver(request)', [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G36 la presa sta fra il messaggio pronto e il trasporto'; Ok = (($iBuild -gt 0) -and ($iClaim -gt $iBuild) -and ($iDeliver -gt $iClaim)) })
    # SITE-PAYPAL-FINISH-1A: incasso dal server a fine richiesta e avviso prima di aprire un secondo pagamento.
    $iTo = $ord.IndexOf('Private Sub RedirectToPayFirstFinish(', [StringComparison]::Ordinal)
    $iKey = $ord.IndexOf('payFirstFinishKey = attemptKey', [StringComparison]::Ordinal)
    $iToEnd = $ord.IndexOf('End Sub', [Math]::Max(0, $iTo), [StringComparison]::Ordinal)
    [void]$list.Add(@{ Name = 'G37 ogni rinvio alla ripresa prenota l''incasso a fine richiesta, fuori dal lock'; Ok = (($iTo -gt 0) -and ($iKey -gt $iTo) -and ($iKey -lt $iToEnd) -and ($ord -match 'Private Sub CompletePayFirstAfterRequest\([^\r\n]*Handles Me\.Unload') -and (-not $inLock.Contains('CompleteOnServer(')) -and (-not $inLock.Contains('ResumeStalled('))) })
    $okStop = $true
    foreach ($pair in @(@('Private Sub StartPayFirst(', 'PayPalPayFirstContext.Issue('), @('Private Sub StartCardPayFirst(', 'BancaSellaPayFirst.StartOrReuse('))) {
        $s0 = $ord.IndexOf($pair[0], [StringComparison]::Ordinal); $s1 = $ord.IndexOf($pair[1], [Math]::Max(0, $s0), [StringComparison]::Ordinal)
        if (($s0 -lt 0) -or ($s1 -lt $s0) -or (-not $ord.Substring($s0, $s1 - $s0).Contains('If StopForOpenPayment(identity, '))) { $okStop = $false }
    }
    [void]$list.Add(@{ Name = 'G38 carta e PayPal avvisano di un pagamento gia aperto prima di aprirne un altro'; Ok = $okStop })
    return $list}

$pf = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'App_Code\PayPalPayFirst.vb'))
$ret = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'paypalreturn.aspx.vb'))
$pay = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'paypalpay.aspx.vb'))
$ord = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'ordine.aspx.vb'))
$wh = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'paypalwebhook.aspx.vb'))
$st = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'App_Code\PayPalPaymentState.vb'))
$snd = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'App_Code\PayPalPayFirstOrderEmail.vb'))
$hostPolicy = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'App_Code\StorefrontCanonicalHostPolicy.vb'))
$returnPolicy = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'App_Code\StorefrontReturnUrlPolicy.vb'))
foreach ($c in @(Get-SourceChecks $pf $ret $pay $ord $wh $st $hostPolicy $returnPolicy $snd)) { Test-Source $c.Name $c.Ok }
$det = [IO.File]::ReadAllText((Join-Path $RepositoryRoot 'documentidettaglio.aspx.vb'))
$iShow = $det.IndexOf('ShowPayPalRecheck(info)', [StringComparison]::Ordinal)
Test-Source 'D01 dettaglio ordine: il ricontrollo si offre prima della regola "paga ora" e porta a paypalrecheck' (($iShow -gt 0) -and ($iShow -lt $det.IndexOf('If Not CanShowPayNow(info) Then', [StringComparison]::Ordinal)) -and $det.Contains('PayPalPayFirstRecovery.CanOfferRecheck(') -and $det.Contains('"paypalrecheck.aspx?id="'))
# --- compilazione ---
$work = Join-Path ([IO.Path]::GetTempPath()) ('ks-paypal-payfirst-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work -ErrorAction Stop | Out-Null
$bin = Join-Path $RepositoryRoot 'Bin'
$runtimeDeps = @('MySql.Data.dll', 'Google.Protobuf.dll', 'BouncyCastle.Cryptography.dll', 'System.Buffers.dll', 'System.Memory.dll',
    'System.Runtime.CompilerServices.Unsafe.dll', 'System.Threading.Tasks.Extensions.dll', 'System.Numerics.Vectors.dll', 'System.Formats.Asn1.dll')
$compileRefs = New-Object System.Collections.ArrayList
foreach ($d in @(Get-ChildItem -LiteralPath $bin -Filter *.dll -File)) {
    try { [void][Reflection.AssemblyName]::GetAssemblyName($d.FullName); [void]$compileRefs.Add('/r:' + $d.FullName); Copy-Item -LiteralPath $d.FullName -Destination (Join-Path $work $d.Name) -Force } catch { }
}
$redirects = foreach ($dependency in $runtimeDeps) {
    $path = Join-Path $bin $dependency
    if (Test-Path -LiteralPath $path) {
        Copy-Item -LiteralPath $path -Destination (Join-Path $work $dependency)
        $assembly = [Reflection.AssemblyName]::GetAssemblyName($path)
        $token = [BitConverter]::ToString($assembly.GetPublicKeyToken()).Replace('-', '').ToLowerInvariant()
        if ($token -and $dependency -ne 'MySql.Data.dll') {
            '<dependentAssembly><assemblyIdentity name="' + $assembly.Name + '" publicKeyToken="' + $token + '" /><bindingRedirect oldVersion="0.0.0.0-' + $assembly.Version + '" newVersion="' + $assembly.Version + '" /></dependentAssembly>'
        }
    }
}
$configXml = '<configuration><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">' + ($redirects -join '') + '</assemblyBinding></runtime></configuration>'

function Build-Harness([string]$AppCodeDir, [string]$ExeName) {
    $exe = Join-Path $work $ExeName
    $files = @(Get-ChildItem -LiteralPath $AppCodeDir -Filter *.vb -File | ForEach-Object { $_.FullName })
    $harness = Join-Path $RepositoryRoot 'Tools\PayPalPayFirstHarness.vb'
    # Elenco in un file: con tutta App_Code la riga di comando supera il limite di Windows.
    $list = $exe + '.rsp'
    [IO.File]::WriteAllLines($list, [string[]]@($files | ForEach-Object { '"' + $_ + '"' }))
    $log = & $vbc /nologo /target:exe /out:$exe /imports:System.Collections.Generic,System.Configuration /r:System.dll /r:System.Data.dll /r:System.Configuration.dll /r:System.Web.dll /r:System.Web.Extensions.dll /r:System.Drawing.dll /r:System.Xml.dll /r:System.Xml.Linq.dll /r:System.Core.dll /r:System.Runtime.Serialization.dll /r:System.Security.dll /r:System.Net.Http.dll /r:System.ComponentModel.DataAnnotations.dll @($compileRefs.ToArray()) $harness ("@" + $list) 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) {
        $first = @($log | Where-Object { $_.ToString() -match 'error' } | Select-Object -First 4 | ForEach-Object { $_.ToString().Substring(0, [Math]::Min(240, $_.ToString().Length)) })
        return @{ ok = $false; exe = $null; log = ($first -join ' | ') }
    }
    [IO.File]::WriteAllText(($exe + '.config'), $configXml, [Text.Encoding]::UTF8)
    return @{ ok = $true; exe = $exe; log = '' }
}

function Invoke-Run([string]$Exe, [switch]$FailFast) {
    $mutex = New-Object System.Threading.Mutex($false, 'Global\KeepStoreLocalLabSql')
    $held = $false
    try {
        try { $held = $mutex.WaitOne(900000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { return @{ exit = 4; failed = @(); result = ''; notReady = @('LAB_BUSY_TIMEOUT'); lines = @() } }
        $argv = @()
        if ($FailFast) { $argv += 'failfast=true' }
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $lines = @(& $Exe @argv 2>&1 | ForEach-Object { $_.ToString() })
        $exit = $LASTEXITCODE
        $ErrorActionPreference = $prev
    } finally {
        if ($held) { try { $mutex.ReleaseMutex() } catch { } }
        $mutex.Dispose()
    }
    $failed = @($lines | Where-Object { $_ -like 'FAIL *' } | ForEach-Object { $_.Substring(5) })
    $result = @($lines | Where-Object { $_ -like 'RESULT *' } | Select-Object -First 1)
    $notReady = @($lines | Where-Object { $_ -match '^(ENV_NOT_READY|LAB_)' })
    return @{ exit = $exit; failed = $failed; result = $(if ($result.Count -gt 0) { $result[0] } else { '' }); notReady = $notReady; lines = $lines }
}

$plain = $null
try {
    if ($PrivateMySql) {
        # La struttura vera si legge dal LAB in sola lettura; si tolgono solo i legami con tabelle che qui non servono.
        . (Join-Path $PSScriptRoot 'KeepStorePrivateMySql.ps1')
        $tables = 'documenti', 'documentipie', 'pagamentitipo', 'tipodocumenti', 'bancasella_ordini_pagati', 'bancasella_checkout_tentativi', 'bancasella_tentativi', 'bancasella_log', 'paypal_checkout_account', 'paypal_checkout_azienda', 'paypal_checkout_tentativi', 'paypal_checkout_transazioni', 'paypal_checkout_eventi'
        $ddl = foreach ($t in $tables) {
            $line = @((Invoke-Lab "SHOW CREATE TABLE $t;") -split "`r?`n" | Where-Object { $_.StartsWith($t + "`tCREATE TABLE") })
            if ($line.Count -ne 1) { Write-Output ('STRUTTURA_NON_LETTA: ' + $t); if ($t -eq 'bancasella_checkout_tentativi') { continue }; exit 1 }
            ($line[0].Substring($t.Length + 1).Replace('\n', "`n") -replace ',\s*CONSTRAINT `[^`]+` FOREIGN KEY \([^)]*\) REFERENCES `[^`]+` \([^)]*\)( ON (DELETE|UPDATE) (CASCADE|RESTRICT|SET NULL|NO ACTION))*', '') + ';'
        }
        Start-PrivateMySql -Database 'prova_paypal'
        $made = Invoke-PrivateSql ($ddl -join "`n") -Write
        if ($made -notmatch 'client exit=0') { Write-Output ('STRUTTURA_NON_CREATA: ' + $made); exit 1 }
        [Environment]::SetEnvironmentVariable('KS_PRIVATE_PIPE', $script:PmPipe, 'Process')
    }
    $cred = Import-Clixml -LiteralPath $credFile
    if ($cred -isnot [pscredential]) { Write-Output 'CREDENTIAL_FILE_NOT_PSCREDENTIAL'; exit 1 }
    $plain = $cred.GetNetworkCredential().Password
    [Environment]::SetEnvironmentVariable('KS_LAB_USER', $cred.UserName, 'Process')
    [Environment]::SetEnvironmentVariable('KS_LAB_PWD', $plain, 'Process')
    [Environment]::SetEnvironmentVariable('KS_LAB_SCHEMA', $Schema, 'Process')
    [Environment]::SetEnvironmentVariable('KS_LAB_PORT', [string]$Port, 'Process')
    $real = Build-Harness (Join-Path $RepositoryRoot 'App_Code') 'real.exe'
    if (-not $real.ok) { Write-Output ('COMPILE_FAILED: ' + $real.log); exit 1 }
    $r = Invoke-Run $real.exe
    if ($r.notReady.Count -gt 0 -or $r.result -eq '') { Write-Output ('NOT_RUN: ' + ($r.notReady -join ' ; ') + ' ' + (($r.lines | Select-Object -Last 3) -join ' | ')); $overall = 1 }
    else {
        Write-Output $r.result
        foreach ($name in $r.failed) { Write-Output ('  FAIL ' + $name); $overall = 1 }
        if ($r.exit -ne 0 -and $r.failed.Count -eq 0) { Write-Output ('  HARNESS_EXIT_' + $r.exit + '_WITHOUT_A_FAILED_CHECK'); $overall = 1 }
        foreach ($l in @($r.lines | Where-Object { $_ -like 'EXC *' -or $_ -like 'DETAIL *' })) { Write-Output ('  ' + $l) }
    }

    if (-not $SkipMutations -and $overall -eq 0) {
        $mutantsFile = Join-Path $PSScriptRoot 'PayPalPayFirstMutants.psd1'
        if (-not (Test-Path -LiteralPath $mutantsFile)) { Write-Output 'MUTANTS_FILE_MISSING'; $overall = 1 }
        else {
            $mutants = @((Import-PowerShellDataFile -LiteralPath $mutantsFile).Mutants)
            $OnlyMutants = @($OnlyMutants | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
            if ($OnlyMutants.Count -gt 0) { $mutants = @($mutants | Where-Object { $OnlyMutants -contains $_.Name }) }
            if ($OnlyMutants.Count -eq 0 -and $mutants.Count -lt 30) { Write-Output ('TOO_FEW_MUTANTS: ' + $mutants.Count); $overall = 1 }
            $survivors = 0
            foreach ($m in $mutants) {
                if ($m.ContainsKey('Source') -and $m.Source) {
                    $srcText = [IO.File]::ReadAllText((Join-Path $RepositoryRoot $m.File))
                    $srcOcc = if ($m.ContainsKey('Occurrence')) { [int]$m.Occurrence } else { 1 }
                    $srcIdx = -1
                    $srcFrom = 0
                    for ($n = 1; $n -le $srcOcc; $n++) { $srcIdx = $srcText.IndexOf($m.Find, $srcFrom, [StringComparison]::Ordinal); if ($srcIdx -lt 0) { break }; $srcFrom = $srcIdx + $m.Find.Length }
                    if ($srcIdx -lt 0) { Write-Output ('  MUTANT ' + $m.Name + ': ANCORA NON TROVATA (test non valido)'); $survivors++; continue }
                    $srcMut = $srcText.Substring(0, $srcIdx) + $m.Replace + $srcText.Substring($srcIdx + $m.Find.Length)
                    $mpf = $pf; $mret = $ret; $mpay = $pay; $mord = $ord; $mwh = $wh; $mst = $st; $mhost = $hostPolicy; $mretpol = $returnPolicy; $msnd = $snd
                    switch ($m.File) { 'App_Code\PayPalPayFirst.vb' { $mpf = $srcMut } 'paypalreturn.aspx.vb' { $mret = $srcMut } 'paypalpay.aspx.vb' { $mpay = $srcMut } 'ordine.aspx.vb' { $mord = $srcMut } 'paypalwebhook.aspx.vb' { $mwh = $srcMut } 'App_Code\PayPalPaymentState.vb' { $mst = $srcMut } 'App_Code\StorefrontCanonicalHostPolicy.vb' { $mhost = $srcMut } 'App_Code\StorefrontReturnUrlPolicy.vb' { $mretpol = $srcMut } 'App_Code\PayPalPayFirstOrderEmail.vb' { $msnd = $srcMut } }
                    $firstFail = @(Get-SourceChecks $mpf $mret $mpay $mord $mwh $mst $mhost $mretpol $msnd | Where-Object { -not $_.Ok } | Select-Object -First 1)
                    if ($firstFail.Count -eq 0) { Write-Output ('  SURVIVED ' + $m.Name); $survivors++; continue }
                    $matchedSrc = $false
                    foreach ($prefix in @($m.ExpectedKill)) { if ($firstFail[0].Name.StartsWith($prefix, [StringComparison]::Ordinal)) { $matchedSrc = $true } }
                    if ($matchedSrc) { Write-Output ('  KILLED ' + $m.Name + ' by ' + $firstFail[0].Name.Substring(0, [Math]::Min(60, $firstFail[0].Name.Length))) }
                    else { Write-Output ('  KILLED_BY_UNEXPECTED_CHECK ' + $m.Name + ': ' + $firstFail[0].Name.Substring(0, [Math]::Min(80, $firstFail[0].Name.Length)) + ' (atteso ' + (@($m.ExpectedKill) -join '|') + ')'); $survivors++ }
                    continue
                }
                $copy = Join-Path $work ('app-' + $m.Name)
                New-Item -ItemType Directory -Path $copy | Out-Null
                Get-ChildItem -LiteralPath (Join-Path $RepositoryRoot 'App_Code') -Filter *.vb -File | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $copy }
                $target = Join-Path $copy $m.File
                $text = [IO.File]::ReadAllText($target)
                $occurrence = if ($m.ContainsKey('Occurrence')) { [int]$m.Occurrence } else { 1 }
                $index = -1
                $from = 0
                for ($n = 1; $n -le $occurrence; $n++) {
                    $index = $text.IndexOf($m.Find, $from, [StringComparison]::Ordinal)
                    if ($index -lt 0) { break }
                    $from = $index + $m.Find.Length
                }
                if ($index -lt 0) { Write-Output ('  MUTANT ' + $m.Name + ': ANCORA NON TROVATA all''occorrenza ' + $occurrence + ' (test non valido)'); $survivors++; continue }
                $mutated = $text.Substring(0, $index) + $m.Replace + $text.Substring($index + $m.Find.Length)
                [IO.File]::WriteAllText($target, $mutated, (New-Object Text.UTF8Encoding($false)))
                $b = Build-Harness $copy ('m-' + $m.Name + '.exe')
                if (-not $b.ok) { Write-Output ('  MUTANT ' + $m.Name + ': non compila (' + $b.log + ')'); $survivors++; continue }
                $r = Invoke-Run $b.exe -FailFast
                if ($r.notReady.Count -gt 0 -or $r.result -eq '') { Write-Output ('  MUTANT ' + $m.Name + ': ESECUZIONE NON VALIDA (LAB non pronto o harness interrotto)'); $survivors++; continue }
                if ($r.failed.Count -gt 0) {
                    $first = $r.failed[0]
                    $matched = $false
                    foreach ($prefix in @($m.ExpectedKill)) { if ($first.StartsWith($prefix, [StringComparison]::Ordinal)) { $matched = $true } }
                    if ($matched) { Write-Output ('  KILLED ' + $m.Name + ' by ' + $first.Substring(0, [Math]::Min(60, $first.Length))) }
                    else { Write-Output ('  KILLED_BY_UNEXPECTED_CHECK ' + $m.Name + ': ' + $first.Substring(0, [Math]::Min(80, $first.Length)) + ' (atteso ' + (@($m.ExpectedKill) -join '|') + ')'); $survivors++ }
                } else { Write-Output ('  SURVIVED ' + $m.Name); $survivors++ }
                Remove-Item -LiteralPath $copy -Recurse -Force -ErrorAction SilentlyContinue
            }
            if ($survivors -gt 0) { $overall = 1 }
            Write-Output ('Mutanti: ' + $mutants.Count + ', sopravvissuti/non validi: ' + $survivors)
        }
    }

    # Nessun residuo sul LAB a fine corsa (sola lettura).
    $res = Invoke-Lab "SELECT (SELECT COUNT(*) FROM paypal_checkout_tentativi WHERE DatabaseScopeKey='KS_TEST_PF_SCOPE' OR AziendeId IN (9301,9302))+(SELECT COUNT(*) FROM pagamentitipo WHERE id IN (9301,9302))+(SELECT COUNT(*) FROM paypal_checkout_azienda WHERE AziendeId IN (9301,9302))+(SELECT COUNT(*) FROM paypal_checkout_account WHERE CredentialKey='KS_TEST_PF_A') AS residue;"
    if (-not $PrivateMySql -and $res -notmatch "residue\s+0\s*$" -and $res -notmatch "residue\r?\n0") { Write-Output ('LAB_RESIDUE_FOUND: ' + $res); $overall = 1 }
} finally {
    if ($PrivateMySql -and $script:PmPipe) { $stop = Stop-PrivateMySql; if ($stop) { Write-Output $stop; $overall = 1 } }
    foreach ($n in @('KS_PRIVATE_PIPE', 'KS_LAB_USER', 'KS_LAB_PWD', 'KS_LAB_SCHEMA', 'KS_LAB_PORT')) { [Environment]::SetEnvironmentVariable($n, $null, 'Process') }
    $plain = $null
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
if ($overall -eq 0) { Write-Output 'PAYPAL_PAY_FIRST: PASS' } else { Write-Output 'PAYPAL_PAY_FIRST: FAIL' }
exit $overall
