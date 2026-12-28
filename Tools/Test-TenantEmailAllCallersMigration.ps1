[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$checks = 0

function Assert-Check([bool]$Condition, [string]$Code) {
    if (-not $Condition) { throw $Code }
    $script:checks++
    Write-Output ('PASS ' + $Code)
}

function Read-Repo([string]$Path) {
    return [IO.File]::ReadAllText((Join-Path $repo $Path))
}

function Has-OrderedText([string]$Text, [string]$First, [string]$Second) {
    $firstIndex = $Text.IndexOf($First, [StringComparison]::Ordinal)
    if ($firstIndex -lt 0) { return $false }
    return $Text.IndexOf($Second, $firstIndex, [StringComparison]::Ordinal) -gt $firstIndex
}

$composer = Read-Repo 'App_Code\OrderConfirmationEmail.vb'
$order = (Read-Repo 'ordine.aspx.vb') + "`n" + $composer
$registration = Read-Repo 'registrazione.aspx.vb'
$passwordReset = Read-Repo 'App_Code\PasswordResetTokenService.vb'
$modernContact = Read-Repo 'Contattaci.aspx.vb'
$legacyContact = Read-Repo 'main.aspx.vb'
$documents = Read-Repo 'documenti.aspx.vb'
$coupons = Read-Repo 'coupon_utente.aspx.vb'
$master = Read-Repo 'Page.master.vb'
$facade = Read-Repo 'App_Code\TenantEmailDeliveryService.vb'
$contracts = Read-Repo 'App_Code\TenantEmailTransportContracts.vb'
$resolver = Read-Repo 'App_Code\TenantEmailTransportProfileResolver.vb'
$credentialStore = Read-Repo 'App_Code\EmailCredentialStore.vb'
$transport = Read-Repo 'App_Code\MailKitEmailTransport.vb'
$templates = Read-Repo 'App_Code\KeepStoreEmailTemplate.vb'
$runtimeHarness = Read-Repo 'Tools\EmailTransportRuntimeCoreHarness.vb'

Assert-Check ($order -match 'New TenantEmailDeliveryService\(\)\.Deliver\(emailRequest\)') '01_ORDER_CUSTOMER_CENTRAL_FACADE'
Assert-Check ($order -notmatch 'emailRequest\.BccRecipients\.Add|emailRequest\.ReplyToRecipients\.Add' -and
              $order -match 'TenantEmailMessageClassifications\.OrderConfirmation' -and
              $transport -match 'ApplyAdministrativeCopy\(message, profile\)') '02_ORDER_ADMIN_BCC_CENTRAL_PROFILE'
Assert-Check (Has-OrderedText $order 'trns.Commit()' 'SendEmail(') '03_ORDER_EMAIL_AFTER_COMMIT'
$orderSender = [regex]::Match($order, '(?s)Public Function SendEmail\(.*?\n\s*End Function').Value + "`n" +
    [regex]::Match($composer, '(?s)Public Shared Function Build\(.*?\n    End Function').Value
Assert-Check (([regex]::Matches($orderSender, 'TenantEmailDeliveryService\(\)\.Deliver')).Count -eq 1) '04_ORDER_SINGLE_SEND_NO_RETRY'

Assert-Check ($registration -match 'New TenantEmailDeliveryService\(\)\.Deliver\(request\)') '05_REGISTRATION_CENTRAL_FACADE'
Assert-Check ($registration -match 'AccountRegistration' -and $templates -match 'Registrazione account completata') '06_REGISTRATION_CONFIRMATION_PRESERVED'
Assert-Check ($passwordReset -match 'New TenantEmailDeliveryService\(\)\.Deliver\(deliveryRequest\)') '07_PASSWORD_RESET_CENTRAL_FACADE'
Assert-Check ($passwordReset -match 'GenericResetMessage' -and $passwordReset -match 'TryFindDeterministicAccount.*Then\s*\r?\n\s*Return') '08_PASSWORD_RESET_ANTI_ENUMERATION'
Assert-Check ($passwordReset -match 'resetpassword\.aspx' -and $passwordReset -match '\?token=' -and $templates -match 'RenderPasswordReset') '09_PASSWORD_RESET_ONE_TIME_LINK'

Assert-Check ($modernContact -match 'New TenantEmailDeliveryService\(\)\.Deliver\(deliveryRequest\)') '10_CONTACT_MODERN_CENTRAL_FACADE'
Assert-Check ($legacyContact -match 'New TenantEmailDeliveryService\(\)\.Deliver\(deliveryRequest\)') '11_CONTACT_LEGACY_CENTRAL_FACADE'
Assert-Check ($modernContact -match 'ReplyToRecipients\.Add' -and $legacyContact -match 'ReplyToRecipients\.Add') '12_CONTACT_REPLY_TO_PRESERVED'
Assert-Check ($facade -match 'CcRecipients' -and $facade -match 'AddAddresses\(message\.Cc') '13_FACADE_CC_SUPPORTED'
Assert-Check ($facade -match 'BccRecipients' -and $facade -match 'AddAddresses\(message\.Bcc') '14_FACADE_BCC_SUPPORTED'
Assert-Check ($facade -match 'TenantEmailAttachment' -and $facade -match 'builder\.Attachments\.Add') '15_FACADE_ATTACHMENTS_SUPPORTED'
Assert-Check ($registration -match 'AccountProfileUpdated' -and $registration -match 'Email\("Profilo aggiornato sul sito ", 2\)') '16_PROFILE_UPDATE_CENTRAL_FACADE'

Assert-Check ($documents -match 'INSERT INTO INVIADOCUMENTI') '17_DOCUMENT_QUEUE_PRESERVED'
Assert-Check ($coupons -match 'INVIADOCUMENTI' -and $coupons -notmatch '(?i)\bSmtpClient\b|System\.Net\.Mail|TenantEmailDeliveryService') '18_EXTERNAL_DOCUMENT_SENDER_BOUNDARY'
Assert-Check ($order -match 'LoadOrderEmailBrandData\(conn, receiptAziendaId\)' -and $order -match '\.AziendaId\s*=\s*receiptAziendaId') '19_ORDER_TENANT_FROM_PERSISTED_DOCUMENT'
Assert-Check ($modernContact -match 'StorefrontSeoTenantContext\.Resolve\(HttpContext\.Current\)') '20_CONTACT_MODERN_SERVER_TENANT'
Assert-Check ($legacyContact -match 'StorefrontSeoTenantContext\.Resolve\(HttpContext\.Current\)') '21_CONTACT_LEGACY_SERVER_TENANT'
Assert-Check ($registration -match 'StorefrontSeoTenantContext\.Resolve\(HttpContext\.Current\)') '22_REGISTRATION_SERVER_TENANT'
Assert-Check ($passwordReset -match '\.AziendaId\s*=\s*companyInfo\.AziendaId') '23_RESET_SERVER_TENANT'
Assert-Check ($facade -match 'Private Const TransactionalPurpose As String = "TRANSACTIONAL"' -and $facade -match '\.Purpose = TransactionalPurpose') '24_TRANSACTIONAL_PURPOSE_ENFORCED'

Assert-Check ($resolver -match 'TenantEmailTransportProfileState\.Disabled') '25_DISABLED_PROFILE_FAIL_CLOSED'
Assert-Check ($resolver -match 'NOT_VERIFIED' -and $resolver -match 'TenantEmailTransportProfileState\.NotOperational') '26_UNVERIFIED_PROFILE_FAIL_CLOSED'
Assert-Check ($credentialStore -match '\^dpapi-v1:' -and $resolver -match 'TryParseReference\(value, parts\)' -and $resolver -match 'CredentialMissing') '27_PLACEHOLDER_REFERENCE_REJECTED'
Assert-Check ($resolver -match 'String\.IsNullOrWhiteSpace\(record\.CredentialReference\)' -and $resolver -match 'CredentialMissing') '28_MISSING_CREDENTIAL_FAIL_CLOSED'
Assert-Check ($resolver -match 'SchemaUnavailable' -and $resolver -match 'NotConfigured') '29_SCHEMA_AND_EMPTY_PROFILE_FAIL_CLOSED'
Assert-Check ($runtimeHarness -match 'FACADE_DISABLED_NO_FALLBACK' -and $runtimeHarness -match 'FACADE_CREDENTIAL_MISSING_NO_FALLBACK') '30_ZERO_LEGACY_FALLBACK_HARNESS'

$runtimePaths = @(& git -C $repo ls-files -- '*.vb' '*.aspx' '*.ashx') | Where-Object { $_ -notlike 'Tools/*' -and $_ -notlike 'Database Taikun/*' }
$legacyViolations = New-Object System.Collections.Generic.List[string]
foreach ($relative in $runtimePaths) {
    if ($relative -eq 'App_Code/MailKitEmailTransport.vb') { continue }
    $text = Read-Repo ($relative.Replace('/', '\'))
    if ($text -match '(?i)System\.Net\.Mail|\bSmtpClient\b|\bMailMessage\b') { $legacyViolations.Add($relative) }
}
Assert-Check ($legacyViolations.Count -eq 0) '31_ZERO_DIRECT_SMTP_APPLICATION_CALLERS'
$callerText = @($order, $registration, $passwordReset, $modernContact, $legacyContact, $documents, $coupons, $master) -join "`n"
Assert-Check ($callerText -notmatch '(?i)Password_smtp|User_smtp|Session\s*\(\s*["'']smtp["'']') '32_ZERO_LEGACY_SMTP_READS'
Assert-Check ($templates -match 'non contiene password' -and $templates -notmatch '(?i)AddInfoItem\([^\r\n]+Password') '33_NO_USER_PASSWORD_IN_EMAIL'
Assert-Check ($facade -match 'SafeToken' -and $order -match 'code=" & emailFailureCode & " type=' -and $modernContact -match 'CONTACT_EMAIL_FAILURE type=') '34_SANITIZED_TELEMETRY_ONLY'
Assert-Check (([regex]::Matches($facade, '_transport\.Deliver')).Count -eq 1 -and $facade -notmatch '(?i)retry|Thread\.Sleep') '35_NO_AUTOMATIC_SEND_RETRY'
Assert-Check ($order -match 'receiptAziendaId' -and $order -notmatch '(?i)Session\.Item\("AziendaId"\)\s*=\s*2') '36_ORDER_MULTISTOREFRONT_PROVENANCE'
Assert-Check ($order -match 'If\(orderEmailSent, "completed", "failed"\)' -and $order -match 'Return deliveryResult IsNot Nothing AndAlso deliveryResult\.Status = EmailTransportOperationStatus\.Succeeded') '37_CHECKOUT_EMAIL_OUTCOME_ACCURATE'
Assert-Check ($transport -match 'Class MailKitEmailTransport' -and $facade -match 'Class TenantEmailDeliveryService') '38_RUNTIME_CORE_AND_FACADE_PRESENT'
Assert-Check ((Test-Path -LiteralPath (Join-Path $repo 'Tools\Restore-EmailTransportDependencies.ps1'))) '39_DEPENDENCY_RESTORE_AVAILABLE'

$parseErrors = New-Object System.Collections.Generic.List[string]
foreach ($script in @('Tools\Test-TenantEmailAllCallersMigration.ps1','Tools\Test-MultiProviderTenantEmailRuntimeCore.ps1','Tools\Test-OrderEmailDelivery.ps1','Tools\Test-OrderStorefrontProvenanceEmail.ps1')) {
    $tokens = $null
    $errors = $null
    [void][Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $script), [ref]$tokens, [ref]$errors)
    if (@($errors).Count -gt 0) { $parseErrors.Add($script) }
}
Assert-Check ($parseErrors.Count -eq 0) '40_POWERSHELL_SYNTAX'

$manuals = @('docs\KEEPSTORE_MASTERPLAN_OPERATIVO.md','docs\KEEPSTORE_SYSTEM_BLUEPRINT.md','docs\KEEPSTORE_AI_ASSISTED_SEARCH_BLUEPRINT.md')
$markdownOk = $true
foreach ($manual in $manuals) {
    $text = Read-Repo $manual
    if (([regex]::Matches($text, '(?m)^# ')).Count -ne 1 -or (([regex]::Matches($text, '(?m)^```')).Count % 2) -ne 0) { $markdownOk = $false }
}
Assert-Check $markdownOk '41_CANONICAL_MARKDOWN_STRUCTURE'
Assert-Check ($documents -notmatch '(?i)\bSmtpClient\b|System\.Net\.Mail|TenantEmailDeliveryService') '42_DOCUMENT_PAGE_REMAINS_QUEUE_ONLY'
$statusSender = @(& git -C $repo grep -l -E 'stato ordine|variazione stato' -- '*.vb' 2>$null)
$statusDirect = $false
foreach ($relative in $statusSender) {
    $text = Read-Repo ($relative.Replace('/', '\'))
    if ($text -match '(?i)\bSmtpClient\b|System\.Net\.Mail|TenantEmailDeliveryService') { $statusDirect = $true }
}
Assert-Check (-not $statusDirect) '43_NO_UNDISCLOSED_ORDER_STATUS_SENDER'
Assert-Check ($master -notmatch '(?i)Session\s*\(\s*["''](?:smtp|User_smtp|Password_smtp)["'']' -and
              $master -notmatch '(?i)SELECT\s+\*\s+["'']?\s*&?\s*\r?\n?\s*["'']?FROM\s+aziende') '44_SMTP_CREDENTIALS_REMOVED_FROM_SESSION'

$copyPolicy = [regex]::Match($facade, '(?s)Private Shared Function RequiresAdministrativeCopy\(.*?End Function').Value
Assert-Check ($copyPolicy -match 'Case TenantEmailMessageClassifications\.AccountRegistration,' -and
              $copyPolicy -match 'TenantEmailMessageClassifications\.AccountProfileUpdated,' -and
              $copyPolicy -match 'TenantEmailMessageClassifications\.OrderConfirmation\s+Return True' -and
              $copyPolicy -match 'Case Else\s+Return False' -and
              ([regex]::Matches($copyPolicy, 'TenantEmailMessageClassifications\.')).Count -eq 3) '45_AUTO_BCC_EXACT_CLASSIFICATION_ALLOWLIST'
Assert-Check ($facade -match '\.AdministrativeCopyFromProfileReplyTo = RequiresAdministrativeCopy\(classification\)' -and
              $contracts -match 'Public Property AdministrativeCopyFromProfileReplyTo As Boolean' -and
              $transport -match 'request\.AdministrativeCopyFromProfileReplyTo') '46_AUTO_BCC_INTERNAL_FLAG'
Assert-Check ($transport -match 'Dim address As String = profile\.ReplyToAddress' -and
              $transport -match 'If String\.IsNullOrWhiteSpace\(address\) Then Return' -and
              $transport -match 'message\.Bcc\.Add\(New MailboxAddress\(String\.Empty, address\)\)') '47_AUTO_BCC_AUTHORITATIVE_OPTIONAL_PROFILE_REPLY_TO'
Assert-Check ($transport -match 'ContainsMailbox\(message\.To, address\)' -and
              $transport -match 'ContainsMailbox\(message\.Cc, address\)' -and
              $transport -match 'ContainsMailbox\(message\.Bcc, address\)' -and
              $transport -match 'String\.Equals\(mailbox\.Address, address, StringComparison\.OrdinalIgnoreCase\)') '48_AUTO_BCC_DEDUP_ALL_RECIPIENTS'
Assert-Check ($registration -notmatch 'request\.BccRecipients\.Add|Dim administrativeRecipient' -and
              $passwordReset -match 'TenantEmailMessageClassifications\.PasswordReset' -and
              $passwordReset -notmatch 'BccRecipients\.Add|CcRecipients\.Add') '49_ACCOUNT_CALLER_CLEANUP_RESET_CUSTOMER_ONLY'
Assert-Check ($runtimeHarness -match 'ADMIN_COPY_RESET_LINK_ONLY_IN_CUSTOMER_MESSAGE' -and
              $runtimeHarness -match 'ADMIN_COPY_TENANT_ISOLATION_' -and
              $runtimeHarness -match 'ADMIN_COPY_SINGLE_SEND_SINGLE_PROFILE_') '50_AUTO_BCC_RUNTIME_REGRESSIONS_PRESENT'

Assert-Check ($orderSender -notmatch 'String\.IsNullOrWhiteSpace\(emailBrand\.SupportEmail\)' -and
              $orderSender -match 'ValidateOrderEmailContext\(identity\.CompanyId, receiptAziendaId, recipientEmail' -and
              $orderSender -match 'If Not drTestata\.Read\(\) Then') '51_ORDER_LEGACY_EMAIL_OPTIONAL_SCOPE_REQUIRED'
Assert-Check ($orderSender -match 'BuildOptionalOrderSupportLink\(emailBrand\.SupportEmail\)' -and
              $order -match 'If String\.IsNullOrWhiteSpace\(supportEmail\) Then Return String\.Empty') '52_ORDER_OPTIONAL_LEGACY_MAILTO'
foreach ($code in @('IDENTITY_INVALID', 'ACCOUNT_SCOPE_INVALID', 'DOCUMENT_SCOPE_MISSING', 'PERSISTED_TENANT_MISMATCH', 'RECIPIENT_MISSING', 'COMPANY_BRAND_MISSING', 'BUILD_FAILURE', 'TEMPLATE_FAILURE', 'TRANSPORT_FAILURE')) {
    Assert-Check ($order -match ('ORDER_EMAIL_' + $code)) ('53_ORDER_DIAGNOSTIC_' + $code)
}
foreach ($entry in @(@('MODERN', $modernContact), @('LEGACY', $legacyContact))) {
    Assert-Check ($entry[1] -notmatch '\bToRecipients\.Add|If aziendaEmail = "" Then' -and
                  $entry[1] -match 'TenantEmailMessageClassifications\.ContactRequest' -and
                  $entry[1] -match 'ReplyToRecipients\.Add') ('54_CONTACT_PROFILE_PRIMARY_' + $entry[0])
}
Assert-Check ($facade -match 'classification = TenantEmailMessageClassifications\.ContactRequest AndAlso message\.To\.Count = 0' -and
              $facade -match '\.PrimaryRecipientFromProfileReplyTo = primaryRecipientFromProfileReplyTo' -and
              $contracts -match 'Public Property PrimaryRecipientFromProfileReplyTo As Boolean') '55_CONTACT_PRIMARY_FLAG_INTERNAL_ONLY'
Assert-Check ((Has-OrderedText $transport '"PROFILE_REPLY_TO_REQUIRED"' '_credentialStore.Read') -and
              $transport -match 'ApplyPrimaryRecipient\(message, profile\.ReplyToAddress\)') '56_CONTACT_MISSING_REPLY_ZERO_SMTP'
Assert-Check ($registration -notmatch 'If[^\r\n]*(?:AziendaEmail|SupportEmail)' -and
              $registration -match 'brand\.SupportEmail = SessionText\("AziendaEmail"\)' -and
              $runtimeHarness -match 'CUTOVER_EMPTY_LEGACY_BRAND_RENDER_') '57_ACCOUNT_LEGACY_EMAIL_OPTIONAL_BRANDING'
$baselineReset = (@(& git -C $repo show 'e71e1420aabafab45612180f160cb467f74b6bc1:App_Code/PasswordResetTokenService.vb') -join "`n").TrimEnd("`r", "`n")
if ($LASTEXITCODE -ne 0) { throw 'RESET_CONTRACT_BASE_UNAVAILABLE' }
# Trasformazioni DICHIARATE della base (ognuna deve trovare esattamente una occorrenza); tutto il resto del servizio resta identico.
# 1 = cutover delle e-mail (storica); 2-4 = AUTH-RESET-ISSUE-LOCK-1C: impronte facoltative come oggetti, emissione tramite
# PasswordResetTokenIssuance.TryIssue (blocco dell'accesso e confronto dell'e-mail), rimozione del vecchio inserimento.
# 5 = AUTH-ATTEMPT-LIMIT-1A: dopo il commit del cambio password con codice, si toglie il blocco dei tentativi di accesso.
$resetTransforms = @(
    @{ Old = 'companyInfo.AziendaId <= 0 OrElse aziendaEmail = "" Then'; New = 'companyInfo.AziendaId <= 0 Then' },
    @{ Old = (@'
                Dim ipHash As String = HashOptional(GetClientIp(page))
                Dim userAgentHash As String = HashOptional(Convert.ToString(page.Request.UserAgent))
'@ + "`n"); New = (@'
                Dim ipHash As Object = HashOptional(GetClientIp(page))
                Dim userAgentHash As Object = HashOptional(Convert.ToString(page.Request.UserAgent))
'@ + "`n") },
    @{ Old = (@'
                Using tx As MySqlTransaction = conn.BeginTransaction()
                    RevokeActiveTokens(conn, tx, loginId)
                    InsertToken(conn, tx, loginId, tokenHash, ipHash, userAgentHash)
                    tx.Commit()
                End Using
'@ + "`n"); New = (@'
                ' AUTH-RESET-ISSUE-LOCK-1C: il codice nasce solo se, sotto blocco, l'accesso ha ancora l'e-mail a cui verra spedito.
                If Not PasswordResetTokenIssuance.TryIssue(conn, loginId, destinationEmail, tokenHash, ipHash, userAgentHash) Then
                    Return
                End If
'@ + "`n") },
    @{ Old = (@'
    Private Sub InsertToken(ByVal conn As MySqlConnection,
                            ByVal tx As MySqlTransaction,
                            ByVal loginId As Integer,
                            ByVal tokenHash As String,
                            ByVal ipHash As Object,
                            ByVal userAgentHash As Object)

        Const sql As String = "INSERT INTO login_password_reset_tokens " &
                              "(LoginId, TokenHash, CreatedAt, ExpiresAt, UsedAt, RevokedAt, RequestIpHash, UserAgentHash, CreatedBy) " &
                              "VALUES (@loginId, @tokenHash, NOW(), DATE_ADD(NOW(), INTERVAL 30 MINUTE), NULL, NULL, @ipHash, @userAgentHash, 'web_remind')"

        Using cmd As New MySqlCommand(sql, conn, tx)
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("@loginId", loginId)
            cmd.Parameters.AddWithValue("@tokenHash", tokenHash)
            cmd.Parameters.AddWithValue("@ipHash", ipHash)
            cmd.Parameters.AddWithValue("@userAgentHash", userAgentHash)
            cmd.ExecuteNonQuery()
        End Using
    End Sub
'@ + "`n`n"); New = '' },
    @{ Old = (@'
                    tx.Commit()
                    userMessage = "Password aggiornata correttamente. Ora puoi accedere con la nuova password."
'@ + "`n"); New = (@'
                    tx.Commit()
                    ' AUTH-ATTEMPT-LIMIT-1A: il titolare ha ricevuto il codice per e-mail: il blocco dell'accesso si toglie (fuori dalla transazione, mai un errore verso la pagina).
                    KeepStoreAuthAttemptLimitWeb.ClearLogin(HttpContext.Current, loginId)
                    userMessage = "Password aggiornata correttamente. Ora puoi accedere con la nuova password."
'@ + "`n") },
    # SITE-DB-POOLING-1B: la connessione passata a TryIssue (SET SESSION) nasce senza pool.
    @{ Old = (@'
            Using conn As New MySqlConnection(GetConnectionString())
                conn.Open()

                Dim loginId As Integer = 0
'@ + "`n"); New = (@'
            ' SITE-DB-POOLING-1B: PasswordResetTokenIssuance.TryIssue changes innodb_lock_wait_timeout on this connection.
            Using conn As New MySqlConnection(WithoutPooling(GetConnectionString()))
                conn.Open()

                Dim loginId As Integer = 0
'@ + "`n") },
    @{ Old = (@'
    Private Function GetConnectionString() As String
'@ + "`n"); New = (@'
    Private Function WithoutPooling(ByVal connectionString As String) As String
        Dim builder As New MySqlConnectionStringBuilder(connectionString)
        builder.Pooling = False
        Return builder.ConnectionString
    End Function

    Private Function GetConnectionString() As String
'@ + "`n") },
    # UTENTI-INVITO-ACCESSO-1A: revoca del solo codice non spedito, accesso e cliente ancora accesi, origine del codice (invito).
    @{ Old = (@'
                        Using tx As MySqlTransaction = conn.BeginTransaction()
                            RevokeActiveTokens(conn, tx, loginId)
                            tx.Commit()
                        End Using
                    Catch
'@ + "`n"); New = (@'
                        ' UTENTI-INVITO-ACCESSO-1A: solo il codice di questa richiesta; uno piu recente, gia spedito, resta valido.
                        RevokeToken(conn, tokenHash)
                    Catch
'@ + "`n") },
    @{ Old = (@'
                Using cmd As New MySqlCommand("SELECT LoginId FROM login_password_reset_tokens WHERE TokenHash=@hash AND UsedAt IS NULL AND RevokedAt IS NULL AND ExpiresAt >= NOW() LIMIT 1", conn)
                    cmd.CommandType = CommandType.Text
                    cmd.Parameters.AddWithValue("@hash", tokenHash)

                    Dim result As Object = cmd.ExecuteScalar()
                    If result Is Nothing OrElse Convert.IsDBNull(result) Then Return False

                    Dim loginId As Integer = 0
                    If Not Integer.TryParse(Convert.ToString(result), loginId) OrElse loginId <= 0 Then Return False

                    info = New PasswordResetTokenInfo()
                    info.LoginId = loginId
                    Return True
                End Using
'@ + "`n"); New = (@'
                ' UTENTI-INVITO-ACCESSO-1A: accesso e cliente devono essere ancora accesi; l'origine sceglie i testi della pagina.
                Using cmd As New MySqlCommand("SELECT t.LoginId, t.CreatedBy FROM login_password_reset_tokens t INNER JOIN login l ON l.id=t.LoginId WHERE t.TokenHash=@hash AND t.UsedAt IS NULL AND t.RevokedAt IS NULL AND t.ExpiresAt >= NOW() AND " & EnabledAccountCondition & " LIMIT 1", conn)
                    cmd.CommandType = CommandType.Text
                    cmd.Parameters.AddWithValue("@hash", tokenHash)

                    Using dr As MySqlDataReader = cmd.ExecuteReader()
                        If Not dr.Read() Then Return False

                        Dim loginId As Integer = 0
                        If Not Integer.TryParse(Convert.ToString(dr("LoginId")), loginId) OrElse loginId <= 0 Then Return False

                        info = New PasswordResetTokenInfo()
                        info.LoginId = loginId
                        info.IsInvite = KeepStoreAccessInvite.IsInviteOrigin(Convert.ToString(dr("CreatedBy")))
                        Return True
                    End Using
                End Using
'@ + "`n") },
    @{ Old = (@'
                              "WHERE t.TokenHash=@hash AND t.UsedAt IS NULL AND t.RevokedAt IS NULL AND t.ExpiresAt >= NOW() " &
'@ + "`n"); New = (@'
                              "WHERE t.TokenHash=@hash AND t.UsedAt IS NULL AND t.RevokedAt IS NULL AND t.ExpiresAt >= NOW() AND " & EnabledAccountCondition & " " &
'@ + "`n") },
    @{ Old = (@'
    Public Property LoginId As Integer
End Class
'@ + "`n"); New = (@'
    Public Property LoginId As Integer
    Public Property IsInvite As Boolean
End Class
'@ + "`n") },
    @{ Old = (@'
    Private Const MaxPasswordLength As Integer = 25
'@ + "`n"); New = (@'
    Private Const MaxPasswordLength As Integer = 25
    ' Sottoquery e non JOIN: con FOR UPDATE la riga del cliente non viene bloccata.
    Private Const EnabledAccountCondition As String = "l.Abilitato=1 AND (SELECT u.Abilitato FROM utenti u WHERE u.Id=l.UtentiId)=1"
'@ + "`n") },
    @{ Old = (@'
    Private Function TryLoadValidTokenForUpdate(ByVal conn As MySqlConnection,
'@ + "`n"); New = (@'
    Private Sub RevokeToken(ByVal conn As MySqlConnection, ByVal tokenHash As String)
        Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET RevokedAt=NOW() WHERE TokenHash=@hash AND UsedAt IS NULL AND RevokedAt IS NULL", conn)
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("@hash", tokenHash)
            cmd.ExecuteNonQuery()
        End Using
    End Sub

    Private Function TryLoadValidTokenForUpdate(ByVal conn As MySqlConnection,
'@ + "`n") },
    # SITE-TEMPORARY-PASSWORD-1A: la password provvisoria non apre la pagina da sola, il suo titolo vale solo sul sito della sua azienda, non puo diventare la password.
    @{ Old = (@'
    Public Property IsInvite As Boolean
'@ + "`n"); New = (@'
    Public Property IsInvite As Boolean
    Public Property IsTemporary As Boolean
'@ + "`n") },
    @{ Old = (@'
Public Function TryValidateToken(ByVal clearToken As String, ByRef info As PasswordResetTokenInfo) As Boolean
'@); New = (@'
Public Function TryValidateToken(ByVal clearToken As String, ByRef info As PasswordResetTokenInfo, Optional ByVal companyId As Integer = 0) As Boolean
'@) },
    @{ Old = (@'
t.ExpiresAt >= NOW() AND " & EnabledAccountCondition & " LIMIT 1", conn)
                    cmd.CommandType = CommandType.Text
                    cmd.Parameters.AddWithValue("@hash", tokenHash)
'@ + "`n"); New = (@'
t.ExpiresAt >= NOW() AND " & EnabledAccountCondition & " AND " & KeepStoreTemporaryPassword.PageCondition & " LIMIT 1", conn)
                    cmd.CommandType = CommandType.Text
                    cmd.Parameters.AddWithValue("@hash", tokenHash)
                    cmd.Parameters.AddWithValue("@companyId", companyId)
'@ + "`n") },
    @{ Old = (@'
Convert.ToString(dr("CreatedBy")))
                        Return True
'@); New = (@'
Convert.ToString(dr("CreatedBy")))
                        info.IsTemporary = String.Equals(Convert.ToString(dr("CreatedBy")), KeepStoreTemporaryPassword.OriginTitle, StringComparison.Ordinal)
                        Return True
'@) },
    @{ Old = (@'
ByRef userMessage As String) As Boolean
'@); New = (@'
ByRef userMessage As String, Optional ByVal companyId As Integer = 0) As Boolean
'@) },
    @{ Old = (@'
TryLoadValidTokenForUpdate(conn, tx, tokenHash, loginId, currentPassword)
'@); New = (@'
TryLoadValidTokenForUpdate(conn, tx, tokenHash, companyId, loginId, currentPassword)
'@) },
    @{ Old = (@'
                    If Not UpdateLegacyPassword(
'@); New = (@'
                    ' SITE-TEMPORARY-PASSWORD-1A: la provvisoria l'ha letta anche il negozio, non puo diventare la password del cliente.
                    If KeepStoreTemporaryPassword.IsOwnCode(conn, tx, loginId, newPassword) Then
                        tx.Rollback()
                        userMessage = "La nuova password deve essere diversa da quella provvisoria."
                        Return False
                    End If

                    If Not UpdateLegacyPassword(
'@) },
    @{ Old = (@'
ByVal tokenHash As String,
                                                ByRef loginId
'@); New = (@'
ByVal tokenHash As String,
                                                ByVal companyId As Integer,
                                                ByRef loginId
'@) },
    @{ Old = (@'
EnabledAccountCondition & " " &
'@ + "`n"); New = (@'
EnabledAccountCondition & " AND " & KeepStoreTemporaryPassword.PageCondition & " " &
'@ + "`n") },
    @{ Old = (@'
conn, tx)
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("@hash", tokenHash)

            Using dr
'@); New = (@'
conn, tx)
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("@hash", tokenHash)
            cmd.Parameters.AddWithValue("@companyId", companyId)

            Using dr
'@) },
    @{ Old = (@'
                    RevokeActiveTokens(conn, tx, loginId)

                    tx.Commit()
'@); New = (@'
                    RevokeActiveTokens(conn, tx, loginId)

                    Dim account As KeepStoreSecurityRecipient = KeepStoreAccountSecurityNotice.ReadRecipient(conn, tx, loginId)
                    tx.Commit()
'@) },
    @{ Old = (@'
                    KeepStoreAuthAttemptLimitWeb.ClearLogin(HttpContext.Current, loginId)
'@); New = (@'
                    KeepStoreAuthAttemptLimitWeb.ClearLogin(HttpContext.Current, loginId)
                    KeepStoreAccountSecurityNotice.Send(HttpContext.Current, account, KeepStoreAccountSecurityNotice.PasswordChange)
'@) }
)
$expectedReset = $baselineReset
$resetTransformsExact = $true
foreach ($transform in $resetTransforms) {
    $oldText = ([string]$transform.Old).Replace("`r`n", "`n"); $newText = ([string]$transform.New).Replace("`r`n", "`n")
    if (([regex]::Matches($expectedReset, [regex]::Escape($oldText))).Count -ne 1) { $resetTransformsExact = $false }
    $expectedReset = $expectedReset.Replace($oldText, $newText)
}
Assert-Check ($resetTransformsExact -and $passwordReset.Replace("`r`n", "`n").TrimEnd("`r", "`n") -ceq $expectedReset.TrimEnd("`r", "`n")) '58_RESET_ONLY_LEGACY_EMAIL_GATE_CHANGED_ENTIRE_TOKEN_FLOW_IDENTICAL'
$resetIssuance = Read-Repo 'App_Code\PasswordResetTokenIssuance.vb'
Assert-Check ($passwordReset -notmatch 'INSERT INTO login_password_reset_tokens' -and ([regex]::Matches($resetIssuance, 'INSERT INTO login_password_reset_tokens')).Count -eq 1 -and $resetIssuance -match 'FOR UPDATE') '58B_RESET_TOKEN_INSERT_ONLY_IN_LOCKED_ISSUANCE'
Assert-Check ($runtimeHarness -match 'CUTOVER_CONTACT_FAIL_CLOSED_ZERO_SMTP_' -and
              $runtimeHarness -match 'CUTOVER_RESET_TOKEN_ONLY_TO_CUSTOMER' -and
              $runtimeHarness -match 'CUTOVER_CONTACT_PRIMARY_DEDUP_CASE_INSENSITIVE') '59_CUTOVER_FAKE_MATRIX_COVERAGE'

if ($checks -ne 69) { throw ('UNEXPECTED_CHECK_COUNT=' + $checks) }
Write-Output ('TENANT_EMAIL_ALL_CALLERS_MIGRATION_PASS checks=' + $checks)
