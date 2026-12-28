Imports System
Imports System.Collections.Generic
Imports System.IO
Imports System.Text
Imports System.Text.RegularExpressions
Imports MailKit.Security
Imports MimeKit

Public Module KeepStoreLog
    Public Sub Info(ByVal source As String, ByVal message As String, ByVal context As Object)
    End Sub
End Module

Public NotInheritable Class HarnessIdentityProvider
    Implements IEmailDatabaseIdentityProvider

    Public Function GetIdentity(ByVal connectionString As String) As String Implements IEmailDatabaseIdentityProvider.GetIdentity
        If String.Equals(connectionString, "db-b", StringComparison.Ordinal) Then Return New String("b"c, 64)
        Return New String("a"c, 64)
    End Function
End Class

Public NotInheritable Class HarnessProfileSource
    Implements IEmailTransportProfileSource

    Public Property ResultFactory As Func(Of String, Integer, String, EmailTransportProfileSourceResult)
    Public Property LoadCount As Integer

    Public Function Load(ByVal connectionString As String,
                         ByVal aziendaId As Integer,
                         ByVal purpose As String) As EmailTransportProfileSourceResult Implements IEmailTransportProfileSource.Load
        LoadCount += 1
        Return ResultFactory(connectionString, aziendaId, purpose)
    End Function
End Class

Public NotInheritable Class HarnessReadyResolver
    Implements ITenantEmailTransportProfileResolver

    Public Property Profile As TenantEmailTransportProfile
    Public Property ForcedState As Nullable(Of TenantEmailTransportProfileState)
    Public Property NormalResolveCount As Integer
    Public Property VerificationResolveCount As Integer

    Public Function Resolve(ByVal connectionString As String,
                            ByVal aziendaId As Integer,
                            ByVal purpose As String) As TenantEmailTransportProfileResolution Implements ITenantEmailTransportProfileResolver.Resolve
        NormalResolveCount += 1
        Return ResolveCore()
    End Function

    Public Function ResolveForVerification(ByVal connectionString As String,
                                           ByVal aziendaId As Integer,
                                           ByVal purpose As String) As TenantEmailTransportProfileResolution Implements ITenantEmailTransportProfileResolver.ResolveForVerification
        VerificationResolveCount += 1
        Return ResolveCore()
    End Function

    Private Function ResolveCore() As TenantEmailTransportProfileResolution
        If ForcedState.HasValue Then
            Return TenantEmailTransportProfileResolution.Create(ForcedState.Value, "HARNESS_PROFILE_STATE", New String("a"c, 64))
        End If
        Return TenantEmailTransportProfileResolution.Create(TenantEmailTransportProfileState.Ready, "PROFILE_READY", Profile.DatabaseIdentity, Profile)
    End Function
End Class

Public NotInheritable Class HarnessCredentialStore
    Implements IEmailCredentialStore

    Public Property State As EmailCredentialState = EmailCredentialState.Found
    Public Property Secret As String = "synthetic-secret"
    Public Property ReadCount As Integer

    Public Function Read(ByVal credentialReference As String,
                         ByVal databaseIdentity As String,
                         ByVal aziendaId As Integer,
                         ByVal purpose As String) As EmailCredentialReadResult Implements IEmailCredentialStore.Read
        ReadCount += 1
        Dim result As New EmailCredentialReadResult() With {.State = State, .Code = "HARNESS_CREDENTIAL"}
        If State = EmailCredentialState.Found Then result.SetSecret(Encoding.UTF8.GetBytes(Secret))
        Return result
    End Function
End Class

Public NotInheritable Class HarnessTelemetry
    Implements IEmailTransportTelemetrySink

    Public ReadOnly Lines As New List(Of String)()

    Public Sub Record(ByVal line As String) Implements IEmailTransportTelemetrySink.Record
        Lines.Add(line)
    End Sub
End Class

Public NotInheritable Class HarnessSmtpSessionFactory
    Implements IEmailSmtpSessionFactory

    Public Property FailurePhase As String
    Public Property FailureKind As EmailTransportFailureKind
    Public ReadOnly Sessions As New List(Of HarnessSmtpSession)()

    Public Function Create() As IEmailSmtpSession Implements IEmailSmtpSessionFactory.Create
        Dim value As New HarnessSmtpSession() With {.FailurePhase = FailurePhase, .FailureKind = FailureKind}
        Sessions.Add(value)
        Return value
    End Function
End Class

Public NotInheritable Class HarnessSmtpSession
    Implements IEmailSmtpSession

    Public Property FailurePhase As String
    Public Property FailureKind As EmailTransportFailureKind
    Public Property Options As SecureSocketOptions
    Public Property TimeoutMilliseconds As Integer
    Public Property ConnectCount As Integer
    Public Property AuthenticateCount As Integer
    Public Property SendCount As Integer
    Public Property DisconnectCount As Integer
    Public Property SecretObserved As String
    Public ReadOnly ToAddresses As New List(Of String)()
    Public ReadOnly CcAddresses As New List(Of String)()
    Public ReadOnly BccAddresses As New List(Of String)()
    Public ReadOnly ReplyToAddresses As New List(Of String)()
    Public Property FromAddress As String
    Public Property EnvelopeAddress As String
    Public Property HtmlBody As String
    Public Property PlainTextBody As String
    Private _connected As Boolean

    Public Sub ConfigureTimeout(ByVal timeoutMillisecondsValue As Integer) Implements IEmailSmtpSession.ConfigureTimeout
        TimeoutMilliseconds = timeoutMillisecondsValue
    End Sub

    Public Sub Connect(ByVal host As String,
                       ByVal port As Integer,
                       ByVal optionsValue As SecureSocketOptions) Implements IEmailSmtpSession.Connect
        ConnectCount += 1
        Options = optionsValue
        ThrowIf("connect")
        _connected = True
    End Sub

    Public Sub Authenticate(ByVal username As String, ByVal secret As String) Implements IEmailSmtpSession.Authenticate
        AuthenticateCount += 1
        SecretObserved = secret
        ThrowIf("authenticate")
    End Sub

    Public Sub Send(ByVal message As MimeMessage,
                    ByVal envelopeFromAddress As String) Implements IEmailSmtpSession.Send
        SendCount += 1
        ThrowIf("send")
        CaptureAddresses(message.To, ToAddresses)
        CaptureAddresses(message.Cc, CcAddresses)
        CaptureAddresses(message.Bcc, BccAddresses)
        CaptureAddresses(message.ReplyTo, ReplyToAddresses)
        For Each mailbox As MailboxAddress In message.From.Mailboxes
            FromAddress = mailbox.Address
        Next
        EnvelopeAddress = envelopeFromAddress
        HtmlBody = message.HtmlBody
        PlainTextBody = message.TextBody
    End Sub

    Private Shared Sub CaptureAddresses(ByVal source As InternetAddressList, ByVal target As List(Of String))
        For Each mailbox As MailboxAddress In source.Mailboxes
            target.Add(mailbox.Address)
        Next
    End Sub

    Public ReadOnly Property IsConnected As Boolean Implements IEmailSmtpSession.IsConnected
        Get
            Return _connected
        End Get
    End Property

    Public ReadOnly Property LastTlsFailureKind As EmailTransportFailureKind Implements IEmailSmtpSession.LastTlsFailureKind
        Get
            If FailureKind = EmailTransportFailureKind.Certificate OrElse FailureKind = EmailTransportFailureKind.HostnameMismatch Then Return FailureKind
            Return EmailTransportFailureKind.None
        End Get
    End Property

    Public Sub Disconnect(ByVal sendQuit As Boolean) Implements IEmailSmtpSession.Disconnect
        DisconnectCount += 1
        _connected = False
    End Sub

    Public Sub Dispose() Implements IDisposable.Dispose
    End Sub

    Private Sub ThrowIf(ByVal phase As String)
        If String.Equals(FailurePhase, phase, StringComparison.Ordinal) Then
            Throw New EmailSmtpAdapterException(FailureKind, "HARNESS_" & FailureKind.ToString().ToUpperInvariant())
        End If
    End Sub
End Class

Public NotInheritable Class HarnessCaptureTransport
    Implements IEmailTransport

    Public Property Result As EmailDeliveryResult = SuccessResult("HARNESS_OK")
    Public Property ReturnNull As Boolean
    Public Property ThrowOnDeliver As Boolean
    Public Property DeliverCount As Integer
    Public Property LastConnectionString As String
    Public Property LastAziendaId As Integer
    Public Property LastPurpose As String
    Public Property LastClassification As String
    Public Property LastCorrelationId As String
    Public Property ToCount As Integer
    Public Property CcCount As Integer
    Public Property BccCount As Integer
    Public Property ReplyToCount As Integer
    Public Property FromCount As Integer
    Public Property AttachmentCount As Integer
    Public Property AttachmentMimeType As String
    Public Property ToHeader As String
    Public Property CcHeader As String
    Public Property BccHeader As String
    Public Property HtmlBody As String
    Public Property PlainTextBody As String

    Public Function Deliver(ByVal request As EmailTransportRequest) As EmailDeliveryResult Implements IEmailTransport.Deliver
        DeliverCount += 1
        If ThrowOnDeliver Then Throw New InvalidOperationException("synthetic-sensitive-message")
        LastConnectionString = request.ConnectionString
        LastAziendaId = request.AziendaId
        LastPurpose = request.Purpose
        LastClassification = request.Classification
        LastCorrelationId = request.CorrelationId
        ToHeader = request.Message.To.ToString()
        CcHeader = request.Message.Cc.ToString()
        BccHeader = request.Message.Bcc.ToString()
        ToCount = request.Message.To.Count
        CcCount = request.Message.Cc.Count
        BccCount = request.Message.Bcc.Count
        ReplyToCount = request.Message.ReplyTo.Count
        FromCount = request.Message.From.Count
        HtmlBody = request.Message.HtmlBody
        PlainTextBody = request.Message.TextBody
        AttachmentCount = 0
        For Each attachment As MimeEntity In request.Message.Attachments
            AttachmentCount += 1
            AttachmentMimeType = attachment.ContentType.MimeType
        Next
        If ReturnNull Then Return Nothing
        Result.CorrelationId = request.CorrelationId
        Return Result
    End Function

    Public Function VerifyConnection(ByVal connectionString As String,
                                     ByVal aziendaId As Integer,
                                     ByVal purpose As String,
                                     ByVal correlationId As String) As EmailConnectionVerificationResult Implements IEmailTransport.VerifyConnection
        Throw New InvalidOperationException("FACADE_MUST_NOT_VERIFY")
    End Function

    Public Shared Function SuccessResult(ByVal code As String) As EmailDeliveryResult
        Return New EmailDeliveryResult() With {
            .Status = EmailTransportOperationStatus.Succeeded,
            .ProfileState = TenantEmailTransportProfileState.Ready,
            .FailureKind = EmailTransportFailureKind.None,
            .Phase = "send",
            .Code = code,
            .TimestampUtc = DateTime.UtcNow
        }
    End Function
End Class

Public Module EmailTransportRuntimeCoreHarness
    Private _passed As Integer

    Public Sub Main()
        Try
            TestResolverMatrix()
            TestCredentialMatrixAndDpapi()
            TestTransportMatrix()
            TestLegacyEmptyTableGate()
            TestDeliveryFacade()
            TestAdministrativeCopyPolicy()
            TestWebCutoverMatrix()
            TestContactProfileRecipient()
            TestContactFailClosed()
            Console.WriteLine("EMAIL_TRANSPORT_RUNTIME_CORE_PASS checks=" & _passed.ToString())
            Console.WriteLine("PROVISIONING_MODEL=SIMPLIFIED_ADMIN_TOOL")
        Catch ex As Exception
            Dim code = If(System.Text.RegularExpressions.Regex.IsMatch(ex.Message, "^[A-Z0-9_]{3,160}$"), ex.Message, "HARNESS_UNEXPECTED_EXCEPTION")
            Console.WriteLine("HARNESS_FAILURE code=" & code & " type=" & ex.GetType().Name)
            Environment.ExitCode = 1
        End Try
    End Sub

    Private Sub TestResolverMatrix()
        Dim source As New HarnessProfileSource()
        Dim resolver As New TenantEmailTransportProfileResolver(source, New HarnessIdentityProvider())

        source.ResultFactory = Function(c, a, p) SourceResult(False, False)
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.SchemaUnavailable, "01_SCHEMA_UNAVAILABLE")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False)
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.NotConfigured, "02_EMPTY_TABLE")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False, ValidRecord(a, p, False, c))
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.Disabled, "03_DISABLED")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False, ValidRecord(a, p, True, c, "NOT_VERIFIED"))
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.NotOperational, "03A_SEND_REJECTS_NOT_VERIFIED")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False, ValidRecord(a, p, False, c, "NOT_VERIFIED"))
        Assert(resolver.ResolveForVerification("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.Ready, "03B_VERIFICATION_ACCEPTS_DISABLED_NOT_VERIFIED")

        Dim placeholder As TenantEmailTransportProfileRecord = ValidRecord(1, "TRANSACTIONAL", False, "db-a", "NOT_VERIFIED")
        placeholder.CredentialReference = "credential-pending"
        source.ResultFactory = Function(c, a, p) SourceResult(True, False, placeholder)
        Assert(resolver.ResolveForVerification("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.CredentialMissing, "03C_VERIFICATION_REJECTS_PLACEHOLDER")

        Dim revoked As TenantEmailTransportProfileRecord = ValidRecord(1, "TRANSACTIONAL", False, "db-a", "REVOKED")
        source.ResultFactory = Function(c, a, p) SourceResult(True, False, revoked)
        Assert(resolver.ResolveForVerification("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.NotOperational, "03D_VERIFICATION_REJECTS_REVOKED_STATE")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False, ValidRecord(a, p, True, c))
        Dim tenantA = resolver.Resolve("db-a", 1, "TRANSACTIONAL")
        Dim tenantB = resolver.Resolve("db-a", 2, "TRANSACTIONAL")
        Assert(tenantA.State = TenantEmailTransportProfileState.Ready AndAlso tenantA.Profile.AziendaId = 1, "04_TENANT_A")
        Assert(tenantB.State = TenantEmailTransportProfileState.Ready AndAlso tenantB.Profile.AziendaId = 2, "05_TENANT_B")
        Assert(tenantA.Profile.DatabaseIdentity = tenantB.Profile.DatabaseIdentity AndAlso tenantA.Profile.AziendaId <> tenantB.Profile.AziendaId, "06_SAME_DB_DIFFERENT_TENANTS")

        Dim otherDatabase = resolver.Resolve("db-b", 1, "TRANSACTIONAL")
        Assert(otherDatabase.State = TenantEmailTransportProfileState.Ready AndAlso otherDatabase.Profile.DatabaseIdentity <> tenantA.Profile.DatabaseIdentity, "07_DATABASE_ISOLATION")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False, ValidRecord(a, p, True, c), ValidRecord(a, p, True, c))
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.Ambiguous, "08_DUPLICATE_FAIL_CLOSED")

        source.ResultFactory = Function(c, a, p) SourceResult(True, False, ValidRecord(a, p, True, c))
        Dim transactional = resolver.Resolve("db-a", 1, "TRANSACTIONAL")
        Dim marketing = resolver.Resolve("db-a", 1, "MARKETING")
        Assert(transactional.Profile.Purpose = "TRANSACTIONAL" AndAlso marketing.Profile.Purpose = "MARKETING", "09_PURPOSE_ISOLATION")

        Dim missingReference As TenantEmailTransportProfileRecord = ValidRecord(1, "TRANSACTIONAL", True, "db-a")
        missingReference.CredentialReference = String.Empty
        source.ResultFactory = Function(c, a, p) SourceResult(True, False, missingReference)
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.CredentialMissing, "10_CREDENTIAL_REFERENCE_MISSING")

        Dim oauth As TenantEmailTransportProfileRecord = ValidRecord(1, "TRANSACTIONAL", True, "db-a")
        oauth.AuthenticationMode = "OAUTH2"
        source.ResultFactory = Function(c, a, p) SourceResult(True, False, oauth)
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.NotOperational, "11_OAUTH2_NOT_OPERATIONAL")

        Dim technicalCalls As Integer = 0
        source.ResultFactory = Function(c, a, p)
                                   technicalCalls += 1
                                   If technicalCalls = 1 Then Return SourceResult(True, True)
                                   Return SourceResult(True, False, ValidRecord(a, p, True, c))
                               End Function
        Assert(resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.TechnicalError AndAlso
               resolver.Resolve("db-a", 1, "TRANSACTIONAL").State = TenantEmailTransportProfileState.Ready,
               "12_TECHNICAL_ERROR_NOT_CACHED")
    End Sub

    Private Sub TestCredentialMatrixAndDpapi()
        Dim root As String = Path.Combine(Path.GetTempPath(), "KeepStore-EmailCredentialHarness-" & Guid.NewGuid().ToString("N"))
        Dim databaseIdentity As String = New String("a"c, 64)
        Dim reference As String = DpapiEmailCredentialStore.CreateReference(databaseIdentity, 1, "TRANSACTIONAL", New String("c"c, 32))
        Dim parts As EmailCredentialReferenceParts = Nothing
        Assert(DpapiEmailCredentialStore.TryParseReference(reference, parts), "13_REFERENCE_VALID")

        Dim credentialPath As String = DpapiEmailCredentialStore.BuildCredentialPath(root, parts)
        Directory.CreateDirectory(Path.GetDirectoryName(credentialPath))
        Dim synthetic As Byte() = Encoding.UTF8.GetBytes("synthetic-dpapi-secret")
        Try
            Dim envelope As Byte() = DpapiEmailCredentialStore.ProtectForFixture(synthetic, reference)
            File.WriteAllBytes(credentialPath, envelope)
            Assert(Not Encoding.UTF8.GetString(envelope).Contains("synthetic-dpapi-secret"), "14_SECRET_NOT_CLEAR_ON_DISK")

            Dim store As New DpapiEmailCredentialStore(root, Directory.GetCurrentDirectory())
            Using found As EmailCredentialReadResult = store.Read(reference, databaseIdentity, 1, "TRANSACTIONAL")
                If found.State <> EmailCredentialState.Found Then
                    Throw New InvalidOperationException("DPAPI_STATE_" & found.State.ToString() & "_" & found.Code)
                End If
                Dim matches As Boolean = found.UseSecret(Of Boolean)(Function(value) String.Equals(value, "synthetic-dpapi-secret", StringComparison.Ordinal))
                Assert(found.State = EmailCredentialState.Found AndAlso matches, "15_DPAPI_LOCAL_MACHINE_ROUNDTRIP")
            End Using
            Using missing As EmailCredentialReadResult = store.Read(DpapiEmailCredentialStore.CreateReference(databaseIdentity, 1, "TRANSACTIONAL", New String("d"c, 32)), databaseIdentity, 1, "TRANSACTIONAL")
                Assert(missing.State = EmailCredentialState.Missing, "16_CREDENTIAL_FILE_MISSING")
            End Using
            Using invalidScope As EmailCredentialReadResult = store.Read(reference, databaseIdentity, 2, "TRANSACTIONAL")
                Assert(invalidScope.State = EmailCredentialState.Invalid, "17_CREDENTIAL_SCOPE_INVALID")
            End Using
            Dim invalidReference As String = DpapiEmailCredentialStore.CreateReference(databaseIdentity, 1, "TRANSACTIONAL", New String("e"c, 32))
            Dim invalidParts As EmailCredentialReferenceParts = Nothing
            If Not DpapiEmailCredentialStore.TryParseReference(invalidReference, invalidParts) Then
                Throw New InvalidOperationException("INVALID_DPAPI_FIXTURE_REFERENCE")
            End If
            Dim invalidPath As String = DpapiEmailCredentialStore.BuildCredentialPath(root, invalidParts)
            Directory.CreateDirectory(Path.GetDirectoryName(invalidPath))
            File.WriteAllBytes(invalidPath, Encoding.ASCII.GetBytes("KSEMAIL1not-a-dpapi-envelope"))
            Using invalidDpapi As EmailCredentialReadResult = store.Read(invalidReference, databaseIdentity, 1, "TRANSACTIONAL")
                Assert(invalidDpapi.State = EmailCredentialState.Invalid AndAlso
                       invalidDpapi.Code = "CREDENTIAL_DPAPI_INVALID", "17A_CREDENTIAL_DPAPI_INVALID")
            End Using
            Assert(Not Path.GetFullPath(credentialPath).StartsWith(Path.GetFullPath(AppDomain.CurrentDomain.BaseDirectory), StringComparison.OrdinalIgnoreCase), "18_SECRET_OUTSIDE_WEBROOT")
        Finally
            Array.Clear(synthetic, 0, synthetic.Length)
            If Directory.Exists(root) Then Directory.Delete(root, True)
        End Try
    End Sub

    Private Sub TestTransportMatrix()
        Dim credential As New HarnessCredentialStore()

        Dim startFactory As New HarnessSmtpSessionFactory()
        Dim startTelemetry As New HarnessTelemetry()
        Dim startResolver As New HarnessReadyResolver() With {.Profile = Profile(EmailSecurityMode.StartTls, EmailAuthenticationMode.Password)}
        Dim startTransport As New MailKitEmailTransport(startResolver, credential, startFactory, startTelemetry)
        Dim startResult = startTransport.VerifyConnection("unused", 1, "TRANSACTIONAL", "corr-starttls")
        Assert(startResult.Status = EmailTransportOperationStatus.Succeeded AndAlso startFactory.Sessions(0).Options = SecureSocketOptions.StartTls, "19_STARTTLS_EXPLICIT")
        Assert(startFactory.Sessions(0).SendCount = 0 AndAlso startFactory.Sessions(0).DisconnectCount = 1, "20_VERIFY_NO_MAIL_COMMANDS_AND_QUIT")
        Assert(startResolver.VerificationResolveCount = 1 AndAlso startResolver.NormalResolveCount = 0, "20A_VERIFY_USES_ADMIN_RESOLUTION_ONLY")

        Dim implicitFactory As New HarnessSmtpSessionFactory()
        Dim implicitTransport As MailKitEmailTransport = BuildTransport(Profile(EmailSecurityMode.ImplicitTls, EmailAuthenticationMode.AppPassword), credential, implicitFactory, New HarnessTelemetry())
        Dim implicitResult = implicitTransport.VerifyConnection("unused", 1, "TRANSACTIONAL", "corr-implicit")
        Assert(implicitResult.Status = EmailTransportOperationStatus.Succeeded AndAlso implicitFactory.Sessions(0).Options = SecureSocketOptions.SslOnConnect, "21_IMPLICIT_TLS_EXPLICIT")

        AssertFailure(EmailTransportFailureKind.Tls, "22_SERVER_WITHOUT_TLS")
        AssertFailure(EmailTransportFailureKind.Certificate, "23_CERTIFICATE_REJECTED")
        AssertFailure(EmailTransportFailureKind.HostnameMismatch, "24_HOSTNAME_MISMATCH")
        AssertFailure(EmailTransportFailureKind.Authentication, "25_AUTHENTICATION_REJECTED", "authenticate")
        AssertFailure(EmailTransportFailureKind.Timeout, "26_TIMEOUT")

        credential.State = EmailCredentialState.Invalid
        Dim invalidCredentialFactory As New HarnessSmtpSessionFactory()
        Dim invalidCredentialTransport = BuildTransport(Profile(EmailSecurityMode.StartTls, EmailAuthenticationMode.Password), credential, invalidCredentialFactory, New HarnessTelemetry())
        Dim invalidCredentialResult = invalidCredentialTransport.VerifyConnection("unused", 1, "TRANSACTIONAL", "corr-invalid")
        Assert(invalidCredentialResult.FailureKind = EmailTransportFailureKind.Credential AndAlso invalidCredentialFactory.Sessions.Count = 0, "27_INVALID_CREDENTIAL_FAILS_BEFORE_CONNECT")
        credential.State = EmailCredentialState.Found

        Dim deliveryFactory As New HarnessSmtpSessionFactory()
        Dim deliveryTelemetry As New HarnessTelemetry()
        Dim deliveryResolver As New HarnessReadyResolver() With {.Profile = Profile(EmailSecurityMode.StartTls, EmailAuthenticationMode.Password)}
        Dim deliveryTransport As New MailKitEmailTransport(deliveryResolver, credential, deliveryFactory, deliveryTelemetry)
        Dim message As New MimeMessage()
        message.To.Add(New MailboxAddress("Recipient", "recipient@example.invalid"))
        message.Subject = "synthetic"
        message.Body = New TextPart("plain") With {.Text = "synthetic"}
        Dim syntheticDatabase As String = "unused"
        Dim result = deliveryTransport.Deliver(New EmailTransportRequest() With {.ConnectionString = syntheticDatabase, .AziendaId = 1, .Purpose = "TRANSACTIONAL", .CorrelationId = "corr-delivery", .Message = message})
        Assert(result.Status = EmailTransportOperationStatus.Succeeded AndAlso deliveryFactory.Sessions(0).SendCount = 1, "28_SINGLE_SEND_NO_RETRY")
        Assert(deliveryResolver.NormalResolveCount = 1 AndAlso deliveryResolver.VerificationResolveCount = 0, "28A_DELIVERY_CANNOT_USE_ADMIN_RESOLUTION")
        Assert(Not String.Join("|", deliveryTelemetry.Lines.ToArray()).Contains(credential.Secret) AndAlso
               Not String.Join("|", deliveryTelemetry.Lines.ToArray()).Contains("recipient@example.invalid"), "29_SANITIZED_TELEMETRY")
    End Sub

    Private Sub TestLegacyEmptyTableGate()
        Dim source As New HarnessProfileSource()
        source.ResultFactory = Function(c, a, p) SourceResult(True, False)
        Dim resolver As New TenantEmailTransportProfileResolver(source, New HarnessIdentityProvider())
        Dim factory As New HarnessSmtpSessionFactory()
        Dim transport As New MailKitEmailTransport(resolver, New HarnessCredentialStore(), factory, New HarnessTelemetry())
        Dim result = transport.VerifyConnection("db-a", 1, "TRANSACTIONAL", "corr-empty")
        Assert(result.ProfileState = TenantEmailTransportProfileState.NotConfigured AndAlso factory.Sessions.Count = 0, "30_EMPTY_TABLE_LEGACY_UNTOUCHED")
    End Sub

    Private Sub TestDeliveryFacade()
        Dim capture As New HarnessCaptureTransport()
        Dim facade As New TenantEmailDeliveryService(capture, "db-a")
        Dim request As TenantEmailDeliveryRequest = FacadeRequest(1, "facade-correlation-0001")
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = "second@example.invalid", .DisplayName = "Second"})
        request.CcRecipients.Add(New TenantEmailRecipient() With {.Address = "copy@example.invalid", .DisplayName = "Copy"})
        request.BccRecipients.Add(New TenantEmailRecipient() With {.Address = "blind@example.invalid", .DisplayName = "Blind"})
        request.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "reply@example.invalid", .DisplayName = "Reply"})
        request.Attachments.Add(New TenantEmailAttachment() With {.FileName = "synthetic.txt", .ContentType = "text/plain", .ContentBytes = Encoding.UTF8.GetBytes("synthetic")})

        Dim result As EmailDeliveryResult = facade.Deliver(request)
        Assert(result.Status = EmailTransportOperationStatus.Succeeded AndAlso capture.DeliverCount = 1, "31_FACADE_SINGLE_DELIVERY")
        Assert(capture.LastAziendaId = 1, "32_FACADE_TENANT_A")
        Assert(String.Equals(capture.LastPurpose, "TRANSACTIONAL", StringComparison.Ordinal), "33_FACADE_TRANSACTIONAL_ONLY")
        Assert(String.Equals(capture.LastClassification, TenantEmailMessageClassifications.OrderConfirmation, StringComparison.Ordinal), "34_FACADE_CLASSIFICATION")
        Assert(capture.ToCount = 2 AndAlso capture.CcCount = 1 AndAlso capture.BccCount = 1, "35_FACADE_TO_CC_BCC")
        Assert(capture.ReplyToCount = 1, "36_FACADE_REPLY_TO")
        Assert(capture.HtmlBody = "<p>synthetic</p>" AndAlso capture.PlainTextBody = "synthetic", "37_FACADE_HTML_PLAIN")
        Assert(capture.AttachmentCount = 1, "38_FACADE_ATTACHMENT")
        Assert(String.Equals(capture.LastCorrelationId, "facade-correlation-0001", StringComparison.Ordinal), "39_FACADE_CORRELATION")
        Assert(capture.FromCount = 0, "40_FROM_RESERVED_FOR_CENTRAL_TRANSPORT")

        Dim captureB As New HarnessCaptureTransport()
        Dim resultB As EmailDeliveryResult = New TenantEmailDeliveryService(captureB, "db-b").Deliver(FacadeRequest(2, "facade-correlation-0002"))
        Assert(resultB.Status = EmailTransportOperationStatus.Succeeded AndAlso captureB.LastAziendaId = 2, "41_FACADE_TENANT_B")
        Assert(String.Equals(capture.LastConnectionString, "db-a", StringComparison.Ordinal) AndAlso String.Equals(captureB.LastConnectionString, "db-b", StringComparison.Ordinal), "42_FACADE_DATABASE_ISOLATION")

        Dim rejectedTransport As New HarnessCaptureTransport()
        Dim rejectedFacade As New TenantEmailDeliveryService(rejectedTransport, "db-a")
        Dim invalidTenant As TenantEmailDeliveryRequest = FacadeRequest(0, "facade-correlation-0003")
        Assert(rejectedFacade.Deliver(invalidTenant).Code = "EMAIL_FACADE_SCOPE_INVALID" AndAlso rejectedTransport.DeliverCount = 0, "43_FACADE_INVALID_TENANT_FAIL_CLOSED")
        Dim invalidSubject As TenantEmailDeliveryRequest = FacadeRequest(1, "facade-correlation-0004")
        invalidSubject.Subject = "bad" & ControlChars.CrLf & "header"
        Assert(rejectedFacade.Deliver(invalidSubject).Code = "EMAIL_SUBJECT_INVALID" AndAlso rejectedTransport.DeliverCount = 0, "44_FACADE_HEADER_INJECTION_REJECTED")
        Dim invalidTo As TenantEmailDeliveryRequest = FacadeRequest(1, "facade-correlation-0005")
        invalidTo.ToRecipients.Clear()
        Assert(rejectedFacade.Deliver(invalidTo).Code = "EMAIL_TO_INVALID" AndAlso rejectedTransport.DeliverCount = 0, "45_FACADE_RECIPIENT_REQUIRED")
        Dim invalidAttachment As TenantEmailDeliveryRequest = FacadeRequest(1, "facade-correlation-0006")
        invalidAttachment.Attachments.Add(New TenantEmailAttachment() With {.FileName = "..\outside.txt", .ContentType = "text/plain", .ContentBytes = Encoding.UTF8.GetBytes("synthetic")})
        Assert(rejectedFacade.Deliver(invalidAttachment).Code = "EMAIL_ATTACHMENT_INVALID" AndAlso rejectedTransport.DeliverCount = 0, "46_FACADE_ATTACHMENT_PATH_REJECTED")

        Dim nullTransport As New HarnessCaptureTransport() With {.ReturnNull = True}
        Assert(New TenantEmailDeliveryService(nullTransport, "db-a").Deliver(FacadeRequest(1, "facade-correlation-0007")).Code = "EMAIL_TRANSPORT_RESULT_NULL" AndAlso nullTransport.DeliverCount = 1, "47_FACADE_NULL_RESULT_SANITIZED")
        Dim throwingTransport As New HarnessCaptureTransport() With {.ThrowOnDeliver = True}
        Assert(New TenantEmailDeliveryService(throwingTransport, "db-a").Deliver(FacadeRequest(1, "facade-correlation-0008")).Code = "EMAIL_FACADE_FAILURE" AndAlso throwingTransport.DeliverCount = 1, "48_FACADE_EXCEPTION_SANITIZED")

        Dim disabledTransport As New HarnessCaptureTransport() With {.Result = RejectedResult(TenantEmailTransportProfileState.Disabled, "PROFILE_DISABLED")}
        Assert(New TenantEmailDeliveryService(disabledTransport, "db-a").Deliver(FacadeRequest(1, "facade-correlation-0009")).ProfileState = TenantEmailTransportProfileState.Disabled AndAlso disabledTransport.DeliverCount = 1, "49_FACADE_DISABLED_NO_FALLBACK")
        Dim missingTransport As New HarnessCaptureTransport() With {.Result = RejectedResult(TenantEmailTransportProfileState.CredentialMissing, "CREDENTIAL_MISSING")}
        Assert(New TenantEmailDeliveryService(missingTransport, "db-a").Deliver(FacadeRequest(1, "facade-correlation-0010")).ProfileState = TenantEmailTransportProfileState.CredentialMissing AndAlso missingTransport.DeliverCount = 1, "50_FACADE_CREDENTIAL_MISSING_NO_FALLBACK")

        TestFacadeMissingTexts()
    End Sub

    ' EMAIL-RECIPIENT-NAME-1A: un testo non indicato (Nothing) non deve mai fermare l'e-mail con un errore generico.
    Private Sub TestFacadeMissingTexts()
        ' Ricevuta e avviso del recesso, fino alla sessione SMTP finta: indirizzi finali, nessuna copia in piu.
        Dim receipt As TenantEmailDeliveryRequest = FacadeRequest(1, "withdrawal-1-customer")
        receipt.Classification = TenantEmailMessageClassifications.WithdrawalReceipt
        receipt.ToRecipients.Clear()
        receipt.ToRecipients.Add(New TenantEmailRecipient() With {.Address = "customer@example.invalid"})
        AssertUnnamedDelivery(receipt, "customer@example.invalid", "admin-a@example.invalid", "RECEIPT")
        Dim notice As TenantEmailDeliveryRequest = FacadeRequest(1, "withdrawal-1-shop")
        notice.Classification = TenantEmailMessageClassifications.ContactRequest
        notice.ToRecipients.Clear()
        notice.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "customer@example.invalid"})
        AssertUnnamedDelivery(notice, "admin-a@example.invalid", "customer@example.invalid", "SHOP_NOTICE")

        Dim capture As New HarnessCaptureTransport()
        Dim request As TenantEmailDeliveryRequest = FacadeRequest(1, "facade-missing-0001")
        request.CcRecipients.Add(New TenantEmailRecipient() With {.Address = "copy@example.invalid"})
        request.BccRecipients.Add(New TenantEmailRecipient() With {.Address = "blind@example.invalid"})
        Assert(MissingTextCode(capture, request) = "HARNESS_OK" AndAlso capture.CcHeader = "copy@example.invalid" AndAlso capture.BccHeader = "blind@example.invalid", "MISSING_NAME_CC_BCC")
        Assert(capture.ToHeader.Contains("Recipient") AndAlso capture.ToHeader.Contains("recipient@example.invalid"), "GIVEN_NAME_KEPT")

        request = FacadeRequest(1, "facade-missing-0002")
        request.Subject = Nothing
        AssertMissingTextRejected(request, "EMAIL_SUBJECT_INVALID", "SUBJECT")
        request = FacadeRequest(1, "facade-missing-0003")
        request.Classification = Nothing
        AssertMissingTextRejected(request, "EMAIL_CLASSIFICATION_INVALID", "CLASSIFICATION")
        request = FacadeRequest(1, "facade-missing-0004")
        request.ToRecipients.Add(New TenantEmailRecipient() With {.DisplayName = "Synthetic"})
        AssertMissingTextRejected(request, "EMAIL_TO_INVALID", "ADDRESS")
        request = FacadeRequest(1, "facade-missing-0005")
        request.Attachments.Add(New TenantEmailAttachment() With {.ContentType = "text/plain", .ContentBytes = Encoding.UTF8.GetBytes("synthetic")})
        AssertMissingTextRejected(request, "EMAIL_ATTACHMENT_INVALID", "ATTACHMENT_NAME")
        AssertMissingTextRejected(Nothing, "EMAIL_FACADE_SCOPE_INVALID", "REQUEST")
        request = FacadeRequest(1, "facade-missing-0006")
        request.ToRecipients(0).DisplayName = "bad" & ControlChars.Cr & "header"
        AssertMissingTextRejected(request, "EMAIL_TO_INVALID", "NAME_WITH_CR")
        request = FacadeRequest(1, "facade-missing-0007")
        request.ToRecipients(0).DisplayName = "bad" & ControlChars.Lf & "header"
        AssertMissingTextRejected(request, "EMAIL_TO_INVALID", "NAME_WITH_LF")

        capture = New HarnessCaptureTransport()
        request = FacadeRequest(1, Nothing)
        request.Attachments.Add(New TenantEmailAttachment() With {.FileName = "synthetic.txt", .ContentBytes = Encoding.UTF8.GetBytes("synthetic")})
        Assert(MissingTextCode(capture, request) = "HARNESS_OK" AndAlso capture.AttachmentMimeType = "application/octet-stream", "MISSING_ATTACHMENT_TYPE")
        Assert(Regex.IsMatch(capture.LastCorrelationId, "\A[0-9a-f]{32}\z"), "MISSING_CORRELATION_GENERATED")

        ' Il messaggio e gia partito: un esito senza fase o codice non deve diventare un fallimento, altrimenti si rispedisce.
        capture = New HarnessCaptureTransport() With {.Result = New EmailDeliveryResult() With {.Status = EmailTransportOperationStatus.Succeeded}}
        Assert(New TenantEmailDeliveryService(capture, "db-a").Deliver(FacadeRequest(1, "facade-missing-0008")).Status = EmailTransportOperationStatus.Succeeded AndAlso
               capture.DeliverCount = 1, "SENT_RESULT_WITHOUT_CODE_KEPT")
    End Sub

    Private Sub AssertUnnamedDelivery(ByVal request As TenantEmailDeliveryRequest, ByVal toAddress As String, ByVal replyTo As String, ByVal code As String)
        Dim sent As HarnessSmtpSession = DeliverAdministrativeFixture(request, "db-a", "admin-a@example.invalid", "UNNAMED_" & code)
        Assert(sent.ToAddresses.Count = 1 AndAlso sent.ToAddresses(0) = toAddress AndAlso sent.CcAddresses.Count = 0 AndAlso sent.BccAddresses.Count = 0 AndAlso
               sent.ReplyToAddresses.Count = 1 AndAlso sent.ReplyToAddresses(0) = replyTo, "UNNAMED_ROUTE_" & code)
    End Sub

    Private Sub AssertMissingTextRejected(ByVal request As TenantEmailDeliveryRequest, ByVal expected As String, ByVal code As String)
        Dim capture As New HarnessCaptureTransport()
        Dim actual As String = MissingTextCode(capture, request)
        Assert(actual = expected AndAlso capture.DeliverCount = 0, "MISSING_TEXT_" & code & "_" & actual)
    End Sub

    Private Function MissingTextCode(ByVal transport As IEmailTransport, ByVal request As TenantEmailDeliveryRequest) As String
        Try
            Return New TenantEmailDeliveryService(transport, "db-a").Deliver(request).Code
        Catch ex As Exception
            Return "THROWN_" & ex.GetType().Name
        End Try
    End Function

    Private Sub TestAdministrativeCopyPolicy()
        Dim included As String() = {TenantEmailMessageClassifications.AccountRegistration,
                                    TenantEmailMessageClassifications.AccountProfileUpdated,
                                    TenantEmailMessageClassifications.OrderConfirmation}
        For Each classification As String In included
            Dim request = AdministrativeRequest(1, classification)
            Dim sent = DeliverAdministrativeFixture(request, "db-a", "admin-a@example.invalid", classification)
            Assert(sent.ToAddresses.Count = 1 AndAlso sent.ToAddresses(0) = "customer-a@example.invalid" AndAlso
                   sent.ReplyToAddresses.Count = 1 AndAlso sent.ReplyToAddresses(0) = "admin-a@example.invalid" AndAlso
                   sent.BccAddresses.Count = 1 AndAlso sent.BccAddresses(0) = "admin-a@example.invalid", "ADMIN_COPY_INCLUDED_" & classification)
        Next

        Dim excluded As String() = {TenantEmailMessageClassifications.PasswordReset,
                                    TenantEmailMessageClassifications.ContactRequest,
                                    TenantEmailMessageClassifications.DocumentDelivery,
                                    TenantEmailMessageClassifications.AdministrativeNotification,
                                    "UNKNOWN_CLASSIFICATION"}
        For Each classification As String In excluded
            Dim request = AdministrativeRequest(1, classification)
            If classification = TenantEmailMessageClassifications.ContactRequest Then
                request.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "contact@example.invalid", .DisplayName = "Synthetic"})
            End If
            If classification = TenantEmailMessageClassifications.PasswordReset Then
                request.PlainTextBody = "https://store.example.invalid/resetpassword.aspx?token=synthetic-reset-only"
                request.HtmlBody = "<a href=""" & request.PlainTextBody & """>Reset</a>"
            End If
            Dim sent = DeliverAdministrativeFixture(request, "db-a", "admin-a@example.invalid", classification)
            Assert(sent.BccAddresses.Count = 0 AndAlso sent.CcAddresses.Count = 0 AndAlso
                   sent.ToAddresses.Count = 1 AndAlso sent.ToAddresses(0) = "customer-a@example.invalid", "ADMIN_COPY_EXCLUDED_" & classification)
            Dim reply As String = If(classification = TenantEmailMessageClassifications.ContactRequest, "contact@example.invalid", "admin-a@example.invalid")
            Assert(sent.ReplyToAddresses.Count = 1 AndAlso sent.ReplyToAddresses(0) = reply, "ADMIN_COPY_REPLY_TO_" & classification)
            If classification = TenantEmailMessageClassifications.PasswordReset Then
                Assert(sent.PlainTextBody = request.PlainTextBody AndAlso sent.HtmlBody = request.HtmlBody,
                       "ADMIN_COPY_RESET_LINK_ONLY_IN_CUSTOMER_MESSAGE")
            End If
        Next

        For Each recipientList As String In New String() {"TO", "CC", "BCC"}
            Dim request = AdministrativeRequest(1, TenantEmailMessageClassifications.AccountRegistration)
            Dim recipient As New TenantEmailRecipient() With {.Address = "ADMIN-A@example.invalid", .DisplayName = "Synthetic"}
            Select Case recipientList
                Case "TO" : request.ToRecipients.Add(recipient)
                Case "CC" : request.CcRecipients.Add(recipient)
                Case "BCC" : request.BccRecipients.Add(recipient)
            End Select
            Dim sent = DeliverAdministrativeFixture(request, "db-a", "admin-a@example.invalid", "DEDUP_" & recipientList)
            Assert(sent.BccAddresses.Count = If(recipientList = "BCC", 1, 0), "ADMIN_COPY_DEDUP_" & recipientList)
            Dim occurrences As Integer = 0
            For Each address As String In sent.ToAddresses.ToArray()
                If String.Equals(address, "admin-a@example.invalid", StringComparison.OrdinalIgnoreCase) Then occurrences += 1
            Next
            For Each address As String In sent.CcAddresses.ToArray()
                If String.Equals(address, "admin-a@example.invalid", StringComparison.OrdinalIgnoreCase) Then occurrences += 1
            Next
            For Each address As String In sent.BccAddresses.ToArray()
                If String.Equals(address, "admin-a@example.invalid", StringComparison.OrdinalIgnoreCase) Then occurrences += 1
            Next
            Assert(occurrences = 1, "ADMIN_COPY_DEDUP_CASE_INSENSITIVE_" & recipientList)
        Next

        For Each classification As String In New String() {TenantEmailMessageClassifications.AccountRegistration, TenantEmailMessageClassifications.OrderConfirmation}
            Dim sent = DeliverAdministrativeFixture(AdministrativeRequest(1, classification), "db-a", String.Empty, "EMPTY_" & classification)
            Assert(sent.BccAddresses.Count = 0 AndAlso sent.ReplyToAddresses.Count = 0 AndAlso sent.ToAddresses.Count = 1,
                   "ADMIN_COPY_OPTIONAL_REPLY_TO_" & classification)
        Next

        Dim normalized = DeliverAdministrativeFixture(AdministrativeRequest(1, " account_registration "), "db-a", "admin-a@example.invalid", "NORMALIZED")
        Assert(normalized.BccAddresses.Count = 1, "ADMIN_COPY_NORMALIZED_CLASSIFICATION")
        Dim explicitOrder = AdministrativeRequest(1, TenantEmailMessageClassifications.OrderConfirmation)
        explicitOrder.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "explicit@example.invalid", .DisplayName = "Synthetic"})
        explicitOrder.BccRecipients.Add(New TenantEmailRecipient() With {.Address = "audit@example.invalid", .DisplayName = "Synthetic"})
        Dim explicitSent = DeliverAdministrativeFixture(explicitOrder, "db-a", "admin-a@example.invalid", "EXPLICIT_ORDER")
        Assert(explicitSent.ReplyToAddresses(0) = "explicit@example.invalid" AndAlso explicitSent.BccAddresses.Count = 2 AndAlso
               explicitSent.BccAddresses.Contains("admin-a@example.invalid") AndAlso explicitSent.BccAddresses.Contains("audit@example.invalid"),
               "ADMIN_COPY_PROFILE_SOURCE_NOT_EXPLICIT_REPLY_TO")
        Dim explicitContact = AdministrativeRequest(1, TenantEmailMessageClassifications.ContactRequest)
        explicitContact.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "contact@example.invalid", .DisplayName = "Synthetic"})
        explicitContact.BccRecipients.Add(New TenantEmailRecipient() With {.Address = "audit@example.invalid", .DisplayName = "Synthetic"})
        Dim contactSent = DeliverAdministrativeFixture(explicitContact, "db-a", "admin-a@example.invalid", "EXPLICIT_CONTACT")
        Assert(contactSent.BccAddresses.Count = 1 AndAlso contactSent.BccAddresses(0) = "audit@example.invalid" AndAlso
               contactSent.ReplyToAddresses(0) = "contact@example.invalid", "ADMIN_COPY_EXPLICIT_BCC_PRESERVED")

        For Each connection As String In New String() {"db-a", "db-b"}
            Dim a = DeliverAdministrativeFixture(AdministrativeRequest(1, TenantEmailMessageClassifications.OrderConfirmation), connection, "admin-a@example.invalid", "TENANT_A_" & connection)
            Dim b = DeliverAdministrativeFixture(AdministrativeRequest(2, TenantEmailMessageClassifications.OrderConfirmation), connection, "admin-b@example.invalid", "TENANT_B_" & connection)
            Assert(a.BccAddresses.Count = 1 AndAlso a.BccAddresses(0) = "admin-a@example.invalid" AndAlso
                   a.ReplyToAddresses(0) = "admin-a@example.invalid" AndAlso Not a.BccAddresses.Contains("admin-b@example.invalid") AndAlso
                   b.BccAddresses.Count = 1 AndAlso b.BccAddresses(0) = "admin-b@example.invalid" AndAlso
                   b.ReplyToAddresses(0) = "admin-b@example.invalid" AndAlso Not b.BccAddresses.Contains("admin-a@example.invalid"),
                   "ADMIN_COPY_TENANT_ISOLATION_" & connection)
        Next
        Console.WriteLine("ADMINISTRATIVE_COPY_POLICY_PASS")
    End Sub

    Private Sub TestWebCutoverMatrix()
        Dim brand As New KeepStoreEmailBrandInfo() With {.CompanyName = "Synthetic company", .SupportEmail = String.Empty, .SiteUrl = "https://store.example.invalid"}
        Dim account As New KeepStoreAccountEmailProfile() With {.DisplayName = "Synthetic customer", .Email = "customer-a@example.invalid"}
        For Each classification As String In New String() {TenantEmailMessageClassifications.OrderConfirmation,
                                                           TenantEmailMessageClassifications.AccountRegistration,
                                                           TenantEmailMessageClassifications.AccountProfileUpdated,
                                                           TenantEmailMessageClassifications.PasswordReset}
            Dim rendered As KeepStoreEmailRenderResult
            Select Case classification
                Case TenantEmailMessageClassifications.AccountRegistration
                    rendered = KeepStoreAccountEmailMessages.RenderRegistration(brand, account)
                Case TenantEmailMessageClassifications.AccountProfileUpdated
                    rendered = KeepStoreAccountEmailMessages.RenderProfileUpdated(brand, account)
                Case TenantEmailMessageClassifications.PasswordReset
                    rendered = KeepStorePasswordEmailMessages.RenderPasswordReset(brand, account.DisplayName,
                                "https://store.example.invalid/resetpassword.aspx?token=synthetic-reset-only", 30)
                Case Else
                    Assert(OrderCallerContractFixture.ValidateOrderEmailContext(1, 1, account.Email, brand.CompanyName) = String.Empty,
                           "CUTOVER_ORDER_CONTEXT_NO_LEGACY_EMAIL")
                    Assert(OrderCallerContractFixture.BuildOptionalOrderSupportLink(brand.SupportEmail) = String.Empty,
                           "CUTOVER_ORDER_LEGACY_FOOTER_NO_EMPTY_MAILTO")
                    Dim model As New KeepStoreEmailMessageModel() With {.Brand = brand, .Title = "Synthetic order"}
                    model.Recipient.Email = account.Email
                    rendered = KeepStoreEmailRenderer.Render(model)
            End Select
            Assert(rendered IsNot Nothing AndAlso Not String.IsNullOrWhiteSpace(rendered.HtmlBody) AndAlso
                   Not rendered.HtmlBody.Contains("mailto:"), "CUTOVER_EMPTY_LEGACY_BRAND_RENDER_" & classification)
            Dim request = AdministrativeRequest(1, classification)
            request.HtmlBody = rendered.HtmlBody
            request.PlainTextBody = rendered.PlainTextBody
            Dim sent = DeliverAdministrativeFixture(request, "db-a", "admin-a@example.invalid", "CUTOVER_" & classification)
            Assert(sent.ToAddresses.Count = 1 AndAlso sent.ToAddresses(0) = account.Email AndAlso
                   sent.ReplyToAddresses.Count = 1 AndAlso sent.ReplyToAddresses(0) = "admin-a@example.invalid" AndAlso
                   sent.BccAddresses.Count = If(classification = TenantEmailMessageClassifications.PasswordReset, 0, 1),
                   "CUTOVER_CUSTOMER_ROUTING_" & classification)
            If classification = TenantEmailMessageClassifications.PasswordReset Then
                Assert(sent.HtmlBody.Contains("resetpassword.aspx?token=synthetic-reset-only") AndAlso
                       sent.PlainTextBody.Contains("synthetic-reset-only") AndAlso sent.CcAddresses.Count = 0,
                       "CUTOVER_RESET_TOKEN_ONLY_TO_CUSTOMER")
            End If
        Next
        Assert(OrderCallerContractFixture.ValidateOrderEmailContext(1, 2, account.Email, brand.CompanyName) = "ORDER_EMAIL_PERSISTED_TENANT_MISMATCH",
               "CUTOVER_ORDER_TENANT_MISMATCH")
        Assert(OrderCallerContractFixture.ValidateOrderEmailContext(1, 1, String.Empty, brand.CompanyName) = "ORDER_EMAIL_RECIPIENT_MISSING",
               "CUTOVER_ORDER_MISSING_RECIPIENT")
        Assert(OrderCallerContractFixture.ValidateOrderEmailContext(1, 1, account.Email, String.Empty) = "ORDER_EMAIL_COMPANY_BRAND_MISSING",
               "CUTOVER_ORDER_MISSING_COMPANY")
        Assert(OrderCallerContractFixture.BuildOptionalOrderSupportLink("support@example.invalid").Contains("mailto:support@example.invalid"),
               "CUTOVER_ORDER_OPTIONAL_SUPPORT_PRESENT")
    End Sub

    Private Sub TestContactProfileRecipient()
        Dim brand As New KeepStoreEmailBrandInfo() With {.CompanyName = "Synthetic company", .SupportEmail = String.Empty}
        Dim rendered = KeepStoreContactEmailMessages.RenderContactRequest(brand, "Synthetic customer", "visitor@example.invalid", "Synthetic subject", "Synthetic message")
        For Each caller As String In New String() {"MODERN", "LEGACY"}
            For Each connection As String In New String() {"db-a", "db-b"}
                For Each aziendaId As Integer In New Integer() {1, 2}
                    Dim request = AdministrativeRequest(aziendaId, TenantEmailMessageClassifications.ContactRequest)
                    request.ToRecipients.Clear()
                    request.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "visitor@example.invalid", .DisplayName = "Synthetic customer"})
                    request.HtmlBody = rendered.HtmlBody
                    request.PlainTextBody = rendered.PlainTextBody
                    Dim target = If(aziendaId = 1, "admin-a@example.invalid", "admin-b@example.invalid")
                    Dim sent = DeliverAdministrativeFixture(request, connection, target, "CONTACT_" & caller & "_" & connection & "_" & aziendaId)
                    Assert(sent.ToAddresses.Count = 1 AndAlso sent.ToAddresses(0) = target AndAlso sent.CcAddresses.Count = 0 AndAlso
                           sent.BccAddresses.Count = 0 AndAlso sent.ReplyToAddresses.Count = 1 AndAlso sent.ReplyToAddresses(0) = "visitor@example.invalid",
                           "CUTOVER_CONTACT_PROFILE_TO_CUSTOMER_REPLY_" & caller & "_" & connection & "_" & aziendaId)
                Next
            Next
        Next
        Dim dedup = AdministrativeRequest(1, TenantEmailMessageClassifications.ContactRequest)
        dedup.ToRecipients.Clear()
        dedup.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "visitor@example.invalid", .DisplayName = "Synthetic customer"})
        dedup.CcRecipients.Add(New TenantEmailRecipient() With {.Address = "ADMIN-A@example.invalid", .DisplayName = "Synthetic"})
        dedup.BccRecipients.Add(New TenantEmailRecipient() With {.Address = "Admin-A@example.invalid", .DisplayName = "Synthetic"})
        Dim dedupSent = DeliverAdministrativeFixture(dedup, "db-a", "admin-a@example.invalid", "CONTACT_DEDUP")
        Assert(dedupSent.ToAddresses.Count = 1 AndAlso dedupSent.CcAddresses.Count = 0 AndAlso dedupSent.BccAddresses.Count = 0,
               "CUTOVER_CONTACT_PRIMARY_DEDUP_CASE_INSENSITIVE")

        Dim explicitRequest = AdministrativeRequest(1, TenantEmailMessageClassifications.ContactRequest)
        Dim explicitSent = DeliverAdministrativeFixture(explicitRequest, "db-a", "admin-a@example.invalid", "CONTACT_EXPLICIT_TO")
        Assert(explicitSent.ToAddresses.Count = 1 AndAlso explicitSent.ToAddresses(0) = "customer-a@example.invalid",
               "CUTOVER_CONTACT_EXPLICIT_TO_PRESERVED")
        For Each classification As String In New String() {TenantEmailMessageClassifications.OrderConfirmation, TenantEmailMessageClassifications.PasswordReset}
            Dim capture As New HarnessCaptureTransport()
            Dim invalid = AdministrativeRequest(1, classification)
            invalid.ToRecipients.Clear()
            Assert(New TenantEmailDeliveryService(capture, "db-a").Deliver(invalid).Code = "EMAIL_TO_INVALID" AndAlso capture.DeliverCount = 0,
                   "CUTOVER_NO_GENERIC_EMPTY_TO_" & classification)
        Next
        Dim invalidContact = AdministrativeRequest(1, TenantEmailMessageClassifications.ContactRequest)
        invalidContact.ToRecipients(0).Address = "invalid@"
        Dim invalidCapture As New HarnessCaptureTransport()
        Assert(New TenantEmailDeliveryService(invalidCapture, "db-a").Deliver(invalidContact).Code = "EMAIL_TO_INVALID" AndAlso invalidCapture.DeliverCount = 0,
               "CUTOVER_CONTACT_INVALID_EXPLICIT_TO_NOT_REPLACED")

        ' SITE-SIGNUP-NOTICES-1A: avviso al negozio e copia nascosta della conferma, fino alla busta.
        Dim notice = AdministrativeRequest(2, TenantEmailMessageClassifications.AdministrativeNotification)
        notice.ToRecipients.Clear()
        notice.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "visitor@example.invalid", .DisplayName = String.Empty})
        Dim noticeSent = DeliverAdministrativeFixture(notice, "db-a", "admin-b@example.invalid", "SIGNUP_NOTICE")
        Assert(noticeSent.ToAddresses.Count = 1 AndAlso noticeSent.ToAddresses(0) = "admin-b@example.invalid" AndAlso noticeSent.BccAddresses.Count = 0 AndAlso
               noticeSent.ReplyToAddresses.Count = 1 AndAlso noticeSent.ReplyToAddresses(0) = "visitor@example.invalid", "SIGNUP_NOTICE_PROFILE_TO_CUSTOMER_REPLY")
        Dim noticeExplicit = DeliverAdministrativeFixture(AdministrativeRequest(1, TenantEmailMessageClassifications.AdministrativeNotification), "db-a", "admin-a@example.invalid", "SIGNUP_NOTICE_EXPLICIT")
        Assert(noticeExplicit.ToAddresses.Count = 1 AndAlso noticeExplicit.ToAddresses(0) = "customer-a@example.invalid" AndAlso noticeExplicit.BccAddresses.Count = 0, "SIGNUP_NOTICE_EXPLICIT_TO")
        For Each skipCopy As Boolean In New Boolean() {False, True}
            Dim confirmation = AdministrativeRequest(1, TenantEmailMessageClassifications.AccountRegistration)
            confirmation.SkipAdministrativeCopy = skipCopy
            Dim confirmationSent = DeliverAdministrativeFixture(confirmation, "db-a", "admin-a@example.invalid", "SIGNUP_COPY_" & skipCopy.ToString())
            Assert(confirmationSent.ToAddresses.Count = 1 AndAlso confirmationSent.BccAddresses.Count = If(skipCopy, 0, 1), "SIGNUP_COPY_ENVELOPE_" & skipCopy.ToString())
        Next
    End Sub

    Private Sub TestContactFailClosed()
        For Each failure As String In New String() {"REPLY_MISSING", "PROFILE_MISSING", "DISABLED", "NOT_VERIFIED", "CREDENTIAL_MISSING"}
            Dim source As New HarnessProfileSource()
            source.ResultFactory = Function(c As String, a As Integer, p As String) As EmailTransportProfileSourceResult
                                       If failure = "PROFILE_MISSING" Then Return SourceResult(True, False)
                                       Dim record = ValidRecord(a, p, failure <> "DISABLED", c, If(failure = "NOT_VERIFIED", "NOT_VERIFIED", "VERIFIED"))
                                       record.ReplyToAddress = If(failure = "REPLY_MISSING", String.Empty, "admin-a@example.invalid")
                                       Return SourceResult(True, False, record)
                                   End Function
            Dim credentials As New HarnessCredentialStore() With {.State = If(failure = "CREDENTIAL_MISSING", EmailCredentialState.Missing, EmailCredentialState.Found)}
            Dim factory As New HarnessSmtpSessionFactory()
            Dim telemetry As New HarnessTelemetry()
            Dim transport As New MailKitEmailTransport(New TenantEmailTransportProfileResolver(source, New HarnessIdentityProvider()), credentials, factory, telemetry)
            Dim request = AdministrativeRequest(1, TenantEmailMessageClassifications.ContactRequest)
            request.ToRecipients.Clear()
            request.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = "visitor@example.invalid", .DisplayName = "Synthetic customer"})
            Dim result = New TenantEmailDeliveryService(transport, "db-a").Deliver(request)
            Assert(result.Status <> EmailTransportOperationStatus.Succeeded AndAlso factory.Sessions.Count = 0 AndAlso source.LoadCount = 1,
                   "CUTOVER_CONTACT_FAIL_CLOSED_ZERO_SMTP_" & failure)
            If failure = "REPLY_MISSING" Then
                Assert(result.Code = "PROFILE_REPLY_TO_REQUIRED" AndAlso result.Phase = "profile-validation" AndAlso credentials.ReadCount = 0,
                       "CUTOVER_CONTACT_REPLY_REQUIRED_BEFORE_CREDENTIAL_OR_CONNECT")
            End If
            Assert(Not String.Join("|", telemetry.Lines.ToArray()).Contains("@example.invalid"), "CUTOVER_FAILURE_NO_ADDRESS_LOG_" & failure)
        Next
        Dim guardedResolver As New HarnessReadyResolver() With {.Profile = Profile(EmailSecurityMode.StartTls, EmailAuthenticationMode.Password)}
        Dim guardedFactory As New HarnessSmtpSessionFactory()
        Dim guardedTransport As New MailKitEmailTransport(guardedResolver, New HarnessCredentialStore(), guardedFactory, New HarnessTelemetry())
        Using message As New MimeMessage()
            Dim invalid = guardedTransport.Deliver(New EmailTransportRequest() With {
                .ConnectionString = "db-a", .AziendaId = 1, .Purpose = "TRANSACTIONAL", .CorrelationId = "synthetic-internal-flag",
                .Classification = TenantEmailMessageClassifications.OrderConfirmation, .PrimaryRecipientFromProfileReplyTo = True, .Message = message})
            Assert(invalid.Code = "EMAIL_REQUEST_INVALID" AndAlso guardedResolver.NormalResolveCount = 0 AndAlso guardedFactory.Sessions.Count = 0,
                   "CUTOVER_PRIMARY_INTERNAL_FLAG_CANNOT_ROUTE_OTHER_CLASSIFICATION")
        End Using
        Console.WriteLine("WEB_EMAIL_CUTOVER_MATRIX_PASS")
    End Sub

    Private Function AdministrativeRequest(ByVal aziendaId As Integer, ByVal classification As String) As TenantEmailDeliveryRequest
        Dim request = FacadeRequest(aziendaId, "admin-copy-synthetic")
        request.Classification = classification
        request.ToRecipients.Clear()
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = If(aziendaId = 1, "customer-a@example.invalid", "customer-b@example.invalid"), .DisplayName = "Synthetic"})
        Return request
    End Function

    Private Function DeliverAdministrativeFixture(ByVal request As TenantEmailDeliveryRequest,
                                                 ByVal connection As String,
                                                 ByVal replyTo As String,
                                                 ByVal code As String) As HarnessSmtpSession
        Dim source As New HarnessProfileSource()
        source.ResultFactory = Function(c As String, a As Integer, p As String) As EmailTransportProfileSourceResult
                                   Dim record As TenantEmailTransportProfileRecord = ValidRecord(a, p, True, c)
                                   record.ReplyToAddress = replyTo
                                   Return SourceResult(True, False, record)
                               End Function
        Dim resolver As New TenantEmailTransportProfileResolver(source, New HarnessIdentityProvider())
        Dim factory As New HarnessSmtpSessionFactory()
        Dim telemetry As New HarnessTelemetry()
        Dim transport As New MailKitEmailTransport(resolver, New HarnessCredentialStore(), factory, telemetry)
        Dim result = New TenantEmailDeliveryService(transport, connection).Deliver(request)
        Assert(result.Status = EmailTransportOperationStatus.Succeeded AndAlso factory.Sessions.Count = 1,
               "ADMIN_COPY_DELIVERY_" & code & "_" & result.Code)
        Dim sent = factory.Sessions(0)
        Assert(sent.SendCount = 1 AndAlso sent.AuthenticateCount = 1 AndAlso sent.DisconnectCount = 1 AndAlso source.LoadCount = 1,
               "ADMIN_COPY_SINGLE_SEND_SINGLE_PROFILE_" & code)
        Assert(sent.FromAddress = "sender@example.invalid" AndAlso sent.EnvelopeAddress = "envelope@example.invalid" AndAlso
               sent.HtmlBody = request.HtmlBody AndAlso sent.PlainTextBody = request.PlainTextBody, "ADMIN_COPY_MESSAGE_UNCHANGED_" & code)
        Dim logs = String.Join("|", telemetry.Lines.ToArray())
        Assert(Not logs.Contains("@example.invalid") AndAlso Not logs.Contains("synthetic-reset-only") AndAlso
               Not logs.Contains("synthetic-secret"), "ADMIN_COPY_SANITIZED_TELEMETRY_" & code)
        Return sent
    End Function

    Private Function FacadeRequest(ByVal aziendaId As Integer, ByVal correlationId As String) As TenantEmailDeliveryRequest
        Dim request As New TenantEmailDeliveryRequest() With {
            .AziendaId = aziendaId,
            .CorrelationId = correlationId,
            .Classification = TenantEmailMessageClassifications.OrderConfirmation,
            .Subject = "Synthetic subject",
            .HtmlBody = "<p>synthetic</p>",
            .PlainTextBody = "synthetic"
        }
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = "recipient@example.invalid", .DisplayName = "Recipient"})
        Return request
    End Function

    Private Function RejectedResult(ByVal state As TenantEmailTransportProfileState, ByVal code As String) As EmailDeliveryResult
        Return New EmailDeliveryResult() With {
            .Status = EmailTransportOperationStatus.Rejected,
            .ProfileState = state,
            .FailureKind = EmailTransportFailureKind.NotOperational,
            .Phase = "resolve",
            .Code = code,
            .TimestampUtc = DateTime.UtcNow
        }
    End Function

    Private Sub AssertFailure(ByVal kind As EmailTransportFailureKind,
                              ByVal code As String,
                              Optional ByVal phase As String = "connect")
        Dim factory As New HarnessSmtpSessionFactory() With {.FailureKind = kind, .FailurePhase = phase}
        Dim transport = BuildTransport(Profile(EmailSecurityMode.StartTls, EmailAuthenticationMode.Password), New HarnessCredentialStore(), factory, New HarnessTelemetry())
        Dim result = transport.VerifyConnection("unused", 1, "TRANSACTIONAL", "corr-failure")
        Assert(result.FailureKind = kind AndAlso factory.Sessions(0).SendCount = 0, code)
    End Sub

    Private Function BuildTransport(ByVal profileValue As TenantEmailTransportProfile,
                                    ByVal credential As IEmailCredentialStore,
                                    ByVal factory As IEmailSmtpSessionFactory,
                                    ByVal telemetry As IEmailTransportTelemetrySink) As MailKitEmailTransport
        Return New MailKitEmailTransport(New HarnessReadyResolver() With {.Profile = profileValue}, credential, factory, telemetry)
    End Function

    Private Function Profile(ByVal security As EmailSecurityMode,
                             ByVal authentication As EmailAuthenticationMode) As TenantEmailTransportProfile
        Return New TenantEmailTransportProfile(New String("a"c, 64),
                                               1,
                                               1,
                                               "TRANSACTIONAL",
                                               "CUSTOM_SMTP",
                                               "smtp.example.invalid",
                                               If(security = EmailSecurityMode.StartTls, 587, 465),
                                               security,
                                               authentication,
                                               "synthetic-user",
                                               DpapiEmailCredentialStore.CreateReference(New String("a"c, 64), 1, "TRANSACTIONAL", New String("c"c, 32)),
                                               "sender@example.invalid",
                                               "Synthetic",
                                               "reply@example.invalid",
                                               "envelope@example.invalid",
                                               30)
    End Function

    Private Function ValidRecord(ByVal aziendaId As Integer,
                                 ByVal purpose As String,
                                 ByVal enabled As Boolean,
                                 ByVal connectionString As String,
                                 Optional ByVal verificationStatus As String = "VERIFIED") As TenantEmailTransportProfileRecord
        Dim identity As String = If(String.Equals(connectionString, "db-b", StringComparison.Ordinal), New String("b"c, 64), New String("a"c, 64))
        Return New TenantEmailTransportProfileRecord() With {
            .EmailTransportId = aziendaId,
            .AziendaId = aziendaId,
            .Purpose = purpose,
            .ProviderKind = "CUSTOM_SMTP",
            .Host = "smtp.example.invalid",
            .Port = 587,
            .SecurityMode = "STARTTLS",
            .AuthenticationMode = "PASSWORD",
            .Username = "synthetic-user",
            .CredentialReference = DpapiEmailCredentialStore.CreateReference(identity, aziendaId, purpose, New String("c"c, 32)),
            .FromAddress = "sender@example.invalid",
            .FromDisplayName = "Synthetic",
            .ReplyToAddress = "reply@example.invalid",
            .EnvelopeFromAddress = "envelope@example.invalid",
            .TimeoutSeconds = 30,
            .Enabled = enabled,
            .VerificationStatus = verificationStatus,
            .LastVerifiedAtUtc = If(String.Equals(verificationStatus, "VERIFIED", StringComparison.Ordinal), New Nullable(Of DateTime)(DateTime.UtcNow), Nothing),
            .LastVerificationCode = If(String.Equals(verificationStatus, "VERIFIED", StringComparison.Ordinal), "SYNTHETIC_OK", String.Empty)
        }
    End Function

    Private Function SourceResult(ByVal schemaAvailable As Boolean,
                                  ByVal technicalFailure As Boolean,
                                  ParamArray ByVal records() As TenantEmailTransportProfileRecord) As EmailTransportProfileSourceResult
        Dim result As New EmailTransportProfileSourceResult() With {.SchemaAvailable = schemaAvailable, .TechnicalFailure = technicalFailure}
        If records IsNot Nothing Then
            For Each record In records
                result.Records.Add(record)
            Next
        End If
        Return result
    End Function

    Private Sub Assert(ByVal condition As Boolean, ByVal code As String)
        If Not condition Then Throw New InvalidOperationException(code)
        _passed += 1
        Console.WriteLine("PASS " & code)
    End Sub
End Module
