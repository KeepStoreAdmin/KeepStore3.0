Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Text
Imports System.Text.RegularExpressions
Imports MailKit.Security
Imports MimeKit
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-ShopMailbox.ps1 (SITE-EMAIL-PANEL-1A), parte LAB: servizi REALI della posta (KeepStoreShopMailbox, trasporto, resolver, cifratura) sul database
' LAB, con un server di posta FINTO in memoria. Due negozi sintetici, cancellati alla fine. Utente e segreto del LAB arrivano dall'ambiente del processo. Solo ASCII.

Public Module KeepStoreLog
    Public ReadOnly Lines As New List(Of String)()
    Public Sub Info(ByVal area As String, ByVal msg As String, Optional ByVal ctx As System.Web.HttpContext = Nothing)
        Lines.Add(area & " | " & msg)
    End Sub
    Public Sub [Error](ByVal area As String, ByVal msg As String, ByVal ex As Exception, Optional ByVal ctx As System.Web.HttpContext = Nothing)
        Lines.Add(area & " | ERROR | " & msg & If(ex Is Nothing, "", " " & ex.GetType().Name & " " & ex.Message))
    End Sub
End Module

Public NotInheritable Class FakeMail
    Implements IEmailSmtpSessionFactory
    Public Accepts As String = ""
    Public Kind As EmailTransportFailureKind = EmailTransportFailureKind.None
    Public During As Action = Nothing
    Public Connections As Integer = 0
    Public ReadOnly SentTo As New List(Of String)()
    Public LastHost As String = ""
    Public LastUser As String = ""
    Public LastEnvelope As String = ""
    Public LastTimeout As Integer = 0
    Public Function Create() As IEmailSmtpSession Implements IEmailSmtpSessionFactory.Create
        Return New FakeSession(Me)
    End Function
End Class

Public NotInheritable Class FakeSession
    Implements IEmailSmtpSession
    Private ReadOnly _mail As FakeMail
    Public Sub New(ByVal mail As FakeMail)
        _mail = mail
    End Sub
    Public Sub ConfigureTimeout(ByVal timeoutMilliseconds As Integer) Implements IEmailSmtpSession.ConfigureTimeout
        _mail.LastTimeout = timeoutMilliseconds
    End Sub
    Public Sub Connect(ByVal host As String, ByVal port As Integer, ByVal options As SecureSocketOptions) Implements IEmailSmtpSession.Connect
        _mail.Connections += 1
        _mail.LastHost = host & ":" & port.ToString() & ":" & options.ToString()
        If _mail.Kind <> EmailTransportFailureKind.None Then Throw New EmailSmtpAdapterException(_mail.Kind, "FAKE_FAILURE")
    End Sub
    Public Sub Authenticate(ByVal username As String, ByVal secret As String) Implements IEmailSmtpSession.Authenticate
        _mail.LastUser = username
        If _mail.During IsNot Nothing Then _mail.During()
        If secret <> _mail.Accepts Then Throw New MailKit.Security.AuthenticationException("rifiutata " & secret)
    End Sub
    Public Sub Send(ByVal message As MimeMessage, ByVal envelopeFromAddress As String) Implements IEmailSmtpSession.Send
        _mail.LastEnvelope = envelopeFromAddress
        For Each box As MailboxAddress In message.To.Mailboxes
            _mail.SentTo.Add(box.Address)
        Next
    End Sub
    Public ReadOnly Property IsConnected As Boolean Implements IEmailSmtpSession.IsConnected
        Get
            Return False
        End Get
    End Property
    Public ReadOnly Property LastTlsFailureKind As EmailTransportFailureKind Implements IEmailSmtpSession.LastTlsFailureKind
        Get
            Return EmailTransportFailureKind.None
        End Get
    End Property
    Public Sub Disconnect(ByVal sendQuit As Boolean) Implements IEmailSmtpSession.Disconnect
    End Sub
    Public Sub Dispose() Implements IDisposable.Dispose
    End Sub
End Class

Public NotInheritable Class BrokenState
    Implements IEmailTransportStateSink
    Public Calls As Integer = 0
    Public Sub Record(ByVal connectionString As String, ByVal aziendaId As Integer, ByVal purpose As String, ByVal sent As Boolean, ByVal code As String) Implements IEmailTransportStateSink.Record
        Calls += 1
        Throw New InvalidOperationException("stato finto rotto")
    End Sub
End Class

Module ShopMailboxLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private Const ShopA As Integer = 990001
    Private Const ShopB As Integer = 990002
    Private Const Secret As String = " Sentinella-9x&=+/%<b> "
    Private Const TypedField As String = "password"
    Private Const ConfigColumns As String = "ProviderKind,Host,Port,SecurityMode,AuthenticationMode,Username,CredentialReference,FromAddress,FromDisplayName,IFNULL(ReplyToAddress,'-'),IFNULL(EnvelopeFromAddress,'-'),TimeoutSeconds,Enabled,VerificationStatus,IFNULL(LastVerifiedAtUtc,'-'),IFNULL(LastVerificationCode,'-')"
    Private failed As Integer = 0
    Private total As Integer = 0
    Private cs As String = ""
    Private db As MySqlConnection

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        total += 1
        If Not ok Then failed += 1
        Console.WriteLine(If(ok, "OK ", "FAIL ") & name)
    End Sub

    Private Function Scalar(ByVal sql As String) As String
        Using cmd As New MySqlCommand(sql, db)
            Return Convert.ToString(cmd.ExecuteScalar())
        End Using
    End Function

    Private Function Exec(ByVal sql As String) As Integer
        Using cmd As New MySqlCommand(sql, db)
            Return cmd.ExecuteNonQuery()
        End Using
    End Function

    Private Function Config(ByVal shop As Integer) As String
        Return Scalar("SELECT CONCAT_WS('|'," & ConfigColumns & ") FROM aziende_email_transport WHERE AziendeId=" & shop)
    End Function

    Private Function Column(ByVal shop As Integer, ByVal name As String) As String
        Return Scalar("SELECT " & name & " FROM aziende_email_transport WHERE AziendeId=" & shop)
    End Function

    Private Function Ticket(ByVal shop As Integer, ByVal action As String, Optional ByVal minutes As Integer = 5) As String
        Dim value As String = Guid.NewGuid().ToString("N") & Guid.NewGuid().ToString("N")
        Exec("UPDATE aziende_email_transport SET PanelTicketHash=SHA2('" & action & ":" & value & "',256),PanelTicketExpiresAtUtc=DATE_ADD(UTC_TIMESTAMP(6),INTERVAL " & minutes & " MINUTE),UpdatedAtUtc=UpdatedAtUtc WHERE AziendeId=" & shop)
        Return value
    End Function

    Private Function B64(ByVal value As String) As String
        Return Convert.ToBase64String(Encoding.UTF8.GetBytes(value)).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
    End Function

    Private Function SaveBody(ByVal ticketValue As String, Optional ByVal typed As String = Secret, Optional ByVal host As String = " SMTPS.Negozio.Example ", Optional ByVal port As String = "465",
                              Optional ByVal kind As String = "ARUBA", Optional ByVal mode As String = "IMPLICIT_TLS", Optional ByVal shopBox As String = "negozio@example.invalid",
                              Optional ByVal user As String = " Posta@example.invalid ") As String
        Return "azione=salva&biglietto=" & ticketValue & "&tipo=" & B64(kind) & "&server=" & B64(host) & "&porta=" & B64(port) & "&protezione=" & B64(mode) & "&utente=" & B64(user) &
               "&" & TypedField & "=" & B64(typed) & "&mittente=" & B64("posta@example.invalid") & "&nome=" & B64("Negozio di prova") & "&casella=" & B64(shopBox)
    End Function

    Private Function Transport(ByVal mail As FakeMail, Optional ByVal state As IEmailTransportStateSink = Nothing) As MailKitEmailTransport
        Return New MailKitEmailTransport(New TenantEmailTransportProfileResolver(), New DpapiEmailCredentialStore(System.IO.Path.Combine(System.IO.Path.GetTempPath(), "ks-posta-negozio-assente"), "C:\sito-inesistente"), mail, New KeepStoreEmailTransportTelemetrySink(), If(state, New MySqlEmailTransportStateSink()))
    End Function

    Private Function Ask(ByVal mail As FakeMail, ByVal shop As Integer, ByVal body As String) As String
        Dim t As MailKitEmailTransport = Transport(mail)
        Return KeepStoreShopMailbox.Execute(cs, shop, "Negozio" & vbCrLf & "di <prova>", body, t, New TenantEmailDeliveryService(t, cs))
    End Function

    Private Function Order(ByVal mail As FakeMail, ByVal shop As Integer, Optional ByVal connection As String = Nothing, Optional ByVal state As IEmailTransportStateSink = Nothing) As EmailDeliveryResult
        Dim request As New TenantEmailDeliveryRequest() With {.AziendaId = shop, .Classification = "DOCUMENT_DELIVERY", .Subject = "x", .PlainTextBody = "x", .HtmlBody = "x",
            .ToRecipients = New List(Of TenantEmailRecipient) From {New TenantEmailRecipient() With {.Address = "cliente@example.invalid", .DisplayName = "c"}}}
        Return New TenantEmailDeliveryService(Transport(mail, state), If(connection, cs)).Deliver(request)
    End Function

    Private Function Opens(ByVal reference As String, ByVal scope As EmailSealedCredentialScope) As String
        Using r As EmailCredentialReadResult = EmailSealedCredential.Open(reference, scope)
            If r.State <> EmailCredentialState.Found Then Return r.Code
            Return If(r.UseSecret(Function(s As String) s) = Secret, "si", "altra")
        End Using
    End Function

    Private Sub Crypto()
        Dim bytes As Byte() = Encoding.UTF8.GetBytes(Secret)
        Dim tls As EmailSecurityMode = EmailSecurityMode.ImplicitTls
        Dim r As String = EmailSealedCredential.Seal(bytes, New EmailSealedCredentialScope("negozi", 1, "TRANSACTIONAL", "smtp.a.example", 465, tls, "u@a.example"))
        Check(Opens(r, New EmailSealedCredentialScope(" NEGOZI ", 1, "transactional", "SMTP.a.example ", 465, tls, " u@a.example")) = "si", "C1 si apre con la stessa casella, spazi e maiuscole non contano")
        Dim others As New Dictionary(Of String, EmailSealedCredentialScope) From {
            {"database", New EmailSealedCredentialScope("negozi2", 1, "TRANSACTIONAL", "smtp.a.example", 465, tls, "u@a.example")},
            {"azienda", New EmailSealedCredentialScope("negozi", 2, "TRANSACTIONAL", "smtp.a.example", 465, tls, "u@a.example")},
            {"scopo", New EmailSealedCredentialScope("negozi", 1, "MARKETING", "smtp.a.example", 465, tls, "u@a.example")},
            {"server", New EmailSealedCredentialScope("negozi", 1, "TRANSACTIONAL", "smtp.b.example", 465, tls, "u@a.example")},
            {"porta", New EmailSealedCredentialScope("negozi", 1, "TRANSACTIONAL", "smtp.a.example", 587, tls, "u@a.example")},
            {"protezione", New EmailSealedCredentialScope("negozi", 1, "TRANSACTIONAL", "smtp.a.example", 465, EmailSecurityMode.StartTls, "u@a.example")},
            {"utente", New EmailSealedCredentialScope("negozi", 1, "TRANSACTIONAL", "smtp.a.example", 465, tls, "U@a.example")}}
        For Each other As KeyValuePair(Of String, EmailSealedCredentialScope) In others
            Check(Opens(r, other.Value) = "CREDENTIAL_DPAPI_INVALID", "C2 non si apre con un altro valore: " & other.Key)
        Next
        Check(EmailDatabaseIdentityProvider.DatabaseName("Server=a;Port=3306;Database=Negozi") = EmailDatabaseIdentityProvider.DatabaseName("Server=b;Port=3399;Database=negozi"), "C3 indirizzo e porta del database non contano")
        Dim longest As String = EmailSealedCredential.Seal(Encoding.ASCII.GetBytes(New String("x"c, 128)), New EmailSealedCredentialScope(New String("d"c, 64), 1, "TRANSACTIONAL", New String("h"c, 250), 465, tls, New String("u"c, 254)))
        Check(longest.Length <= 512 AndAlso EmailSealedCredential.IsSealed(longest), "C4 password di 128 byte entra nella colonna (" & longest.Length & ")")
        Dim refused As Boolean = False
        Try
            EmailSealedCredential.Seal(New Byte(128) {}, New EmailSealedCredentialScope("d", 1, "TRANSACTIONAL", "h", 465, tls, "u"))
        Catch ex As ArgumentException
            refused = True
        End Try
        Check(refused AndAlso Not EmailSealedCredential.IsSealed("dpapi-v1:" & New String("a"c, 64)) AndAlso Not EmailSealedCredential.IsSealed(longest & vbLf), "C5 oltre misura e altri formati rifiutati")
    End Sub

    Private Sub Run()
        Crypto()
        Dim mail As New FakeMail() With {.Accepts = Secret}
        Dim draft As String = Config(ShopA)

        ' B biglietto
        Check(Ask(mail, ShopA, "azione=prova&biglietto=" & Ticket(ShopA, "prova")) = "casella_mancante", "B0 bozza senza casella del negozio")
        Check(Ask(mail, ShopA, SaveBody(New String("a"c, 64))) = "non_valido" AndAlso mail.Connections = 0, "B1 biglietto sconosciuto")
        Check(Ask(mail, ShopA, SaveBody(Ticket(ShopA, "salva", -1))) = "non_valido" AndAlso Ask(mail, ShopA, SaveBody(Ticket(ShopA, "salva", 60))) = "non_valido" AndAlso mail.Connections = 0, "B2 biglietto scaduto o senza fine")
        Check(Ask(mail, ShopB, SaveBody(Ticket(ShopA, "salva"))) = "non_valido" AndAlso mail.Connections = 0, "B3 biglietto di un altro negozio")
        Check(Ask(mail, ShopA, SaveBody(Ticket(ShopA, "verifica"))) = "non_valido" AndAlso mail.Connections = 0, "B4 biglietto di un'altra azione")

        ' S salvataggio
        mail.Accepts = "altra"
        Check(Ask(mail, ShopA, SaveBody(Ticket(ShopA, "salva"))) = "password_rifiutata" AndAlso Config(ShopA) = draft AndAlso mail.Connections = 1, "S1 password sbagliata: la configurazione resta identica")
        mail.Accepts = Secret
        For Each bad As String In New String() {SaveBody("T", "", "a.example"), SaveBody("T", New String("x"c, 129)), SaveBody("T", "a" & vbLf & "b"), SaveBody("T", Secret, "localhost"), SaveBody("T", Secret, "posta.local"),
                                                SaveBody("T", Secret, "10.0.0.5"), SaveBody("T", Secret, "a.example", "25"), SaveBody("T", Secret, "a.example", "465", "MICROSOFT"),
                                                SaveBody("T", Secret, "a.example", "465", "ARUBA", "NONE"), SaveBody("T", Secret, "a.example", "465", "ARUBA", "STARTTLS", "non una casella"),
                                                SaveBody("T") & "&nome=" & B64("due"), SaveBody("T").Replace("&nome=", "&altro="), SaveBody("T").Replace("&porta=" & B64("465"), "")}
            Dim before As Integer = mail.Connections
            Dim answer As String = Ask(mail, ShopA, bad.Replace("biglietto=T", "biglietto=" & Ticket(ShopA, "salva")))
            Check(answer = "dati_non_validi" AndAlso mail.Connections = before AndAlso Config(ShopA) = draft, "S2 dati non validi fermati prima della posta: " & Regex.Match(bad, "^.{40}").Value.Length & "/" & bad.Length)
        Next
        Exec("UPDATE aziende_email_transport SET EnvelopeFromAddress='vecchio@example.invalid',FailuresSinceLastSent=7 WHERE AziendeId=" & ShopA)
        Dim good As String = Ticket(ShopA, "salva")
        Check(Ask(mail, ShopA, SaveBody(good)) = "salvata", "S3 password giusta salvata")
        Check(mail.LastHost = "smtps.negozio.example:465:SslOnConnect" AndAlso mail.LastUser = "Posta@example.invalid" AndAlso mail.LastTimeout = 10000, "S4 provata sul server scelto, con attesa breve")
        Dim saved As String = Config(ShopA)
        Check(saved.StartsWith("ARUBA|smtps.negozio.example|465|IMPLICIT_TLS|PASSWORD|Posta@example.invalid|dpapi-v2:") AndAlso saved.Contains("|negozio@example.invalid|-|30|0|VERIFIED|") AndAlso
              Column(ShopA, "FailuresSinceLastSent") = "0" AndAlso Column(ShopA, "IFNULL(PanelTicketHash,'-')") = "-", "S5 casella, password cifrata e verifica scritte insieme; posta ancora spenta")
        Check(Ask(mail, ShopA, SaveBody(good)) = "non_valido", "S6 lo stesso biglietto non vale due volte")

        ' Un secondo salvataggio parte e finisce mentre il primo sta ancora provando la posta: vale il secondo.
        Dim inner As String = ""
        Dim second As New FakeMail() With {.Accepts = Secret}
        mail.During = Sub()
                          mail.During = Nothing
                          inner = Ask(second, ShopA, SaveBody(Ticket(ShopA, "salva"), Secret, "nuovo.negozio.example"))
                      End Sub
        Check(Ask(mail, ShopA, SaveBody(Ticket(ShopA, "salva"), Secret, "vecchio.negozio.example")) = "superato" AndAlso inner = "salvata" AndAlso Column(ShopA, "Host") = "nuovo.negozio.example", "S7 due salvataggi insieme: l'ultimo iniziato non viene coperto")
        mail.During = Sub()
                          mail.During = Nothing
                          Exec("UPDATE aziende_email_transport SET PanelTicketHash=NULL WHERE AziendeId=" & ShopA)
                      End Sub
        saved = Config(ShopA)
        Check(Ask(mail, ShopA, SaveBody(Ticket(ShopA, "salva"), Secret, "tardi.negozio.example")) = "superato" AndAlso Config(ShopA) = saved, "S8 biglietto annullato dal gestionale: il salvataggio in ritardo non scrive")
        For Each pair As String In New String() {"Dns posta_non_raggiungibile", "Timeout posta_non_raggiungibile", "Certificate connessione_non_sicura", "Authentication password_rifiutata"}
            mail.Kind = DirectCast([Enum].Parse(GetType(EmailTransportFailureKind), pair.Split(" "c)(0)), EmailTransportFailureKind)
            Check(Ask(mail, ShopA, SaveBody(Ticket(ShopA, "salva"))) = pair.Split(" "c)(1) AndAlso Config(ShopA) = saved, "S9 esito " & pair)
        Next
        mail.Kind = EmailTransportFailureKind.None

        ' V verifica e prova
        Check(Ask(mail, ShopA, "azione=verifica&biglietto=" & Ticket(ShopA, "verifica")) = "verificata" AndAlso mail.SentTo.Count = 0, "V1 verifica senza spedire, anche a posta spenta")
        Check(Ask(mail, ShopA, "azione=prova&biglietto=" & Ticket(ShopA, "prova")) = "posta_spenta" AndAlso mail.SentTo.Count = 0, "V2 prova a posta spenta")
        Exec("UPDATE aziende_email_transport SET Enabled=1 WHERE AziendeId=" & ShopA)
        Check(Ask(mail, ShopA, "azione=prova&biglietto=" & Ticket(ShopA, "prova")) = "spedita" AndAlso String.Join(",", mail.SentTo) = "negozio@example.invalid", "V3 prova spedita alla sola casella del negozio")
        Check(Ask(mail, ShopA, "azione=prova&biglietto=" & Ticket(ShopA, "prova") & "&casella=" & B64("altro@example.invalid")) = "non_valido" AndAlso mail.SentTo.Count = 1, "V4 il destinatario non si sceglie da fuori")
        Check(Ask(mail, ShopB, "azione=verifica&biglietto=" & Ticket(ShopB, "verifica")) = "password_da_reinserire", "V5 negozio in bozza")

        ' D stato delle e-mail
        Dim updated As String = Column(ShopA, "UpdatedAtUtc")
        Check(Order(mail, ShopA).Status = EmailTransportOperationStatus.Succeeded AndAlso Column(ShopA, "TIMESTAMPDIFF(SECOND,LastSentAtUtc,UTC_TIMESTAMP(6))<30") = "1" AndAlso Column(ShopA, "FailuresSinceLastSent") = "0", "D1 partita: data scritta")
        mail.Kind = EmailTransportFailureKind.Timeout
        Call Order(mail, ShopA)
        Call Order(mail, ShopA)
        mail.Kind = EmailTransportFailureKind.None
        Check(Column(ShopA, "CONCAT(FailuresSinceLastSent,LastFailureCode)") = "2FAKE_FAILURE" AndAlso Column(ShopA, "UpdatedAtUtc") = updated, "D2 due non partite contate col motivo, UpdatedAtUtc fermo")
        Dim reference As String = Column(ShopA, "CredentialReference")
        Exec("UPDATE aziende_email_transport SET Host='ladro.example' WHERE AziendeId=" & ShopA)
        Dim connections As Integer = mail.Connections
        Check(Order(mail, ShopA).Code = "CREDENTIAL_DPAPI_INVALID" AndAlso mail.Connections = connections, "D3 server cambiato nel database: la password non esce")
        Exec("UPDATE aziende_email_transport SET Host='nuovo.negozio.example',CredentialReference='dpapi-v1:" & New String("0"c, 64) & ":" & ShopA & ":TRANSACTIONAL:" & New String("1"c, 32) & "',FailuresSinceLastSent=0 WHERE AziendeId=" & ShopA)
        Check(Order(mail, ShopA).Code = "PROFILE_CREDENTIAL_MISSING" AndAlso Column(ShopA, "CONCAT(FailuresSinceLastSent,LastFailureCode)") = "1PROFILE_CREDENTIAL_MISSING", "D4 il fermo del 13/12 (password legata alla porta vecchia) adesso si vede")
        Exec("UPDATE aziende_email_transport SET CredentialReference='" & reference & "' WHERE AziendeId=" & ShopA)
        Check(Order(mail, ShopA).Status = EmailTransportOperationStatus.Succeeded AndAlso Column(ShopA, "FailuresSinceLastSent") = "0", "D5 riparte e il conto torna a zero")
        Dim broken As New BrokenState()
        Check(Order(mail, ShopA, Nothing, broken).Status = EmailTransportOperationStatus.Succeeded AndAlso broken.Calls = 1, "D6 stato non scrivibile: l'e-mail parte lo stesso")
        Check(Order(mail, ShopB).ProfileState = TenantEmailTransportProfileState.Disabled AndAlso Column(ShopB, "CONCAT(FailuresSinceLastSent,IFNULL(LastFailureCode,'-'))") = "0-", "D7 posta spenta: nessun guasto segnato")
        Using locker As New MySqlConnection(cs)
            locker.Open()
            Using tx As MySqlTransaction = locker.BeginTransaction()
                Using hold As New MySqlCommand("SELECT 1 FROM aziende_email_transport WHERE AziendeId=" & ShopA & " FOR UPDATE", locker, tx)
                    hold.ExecuteScalar()
                End Using
                Dim watch As Diagnostics.Stopwatch = Diagnostics.Stopwatch.StartNew()
                Check(Order(mail, ShopA).Status = EmailTransportOperationStatus.Succeeded AndAlso watch.ElapsedMilliseconds < 4000, "D8 riga occupata: l'e-mail parte e aspetta poco (" & watch.ElapsedMilliseconds & " ms)")
                tx.Rollback()
            End Using
        End Using

        ' L riservatezza
        Dim joined As String = String.Join(vbLf, KeepStoreLog.Lines)
        Dim visible As String = joined & Config(ShopA) & Column(ShopA, "IFNULL(LastFailureCode,'')")
        Check(KeepStoreLog.Lines.Count > 40 AndAlso Not visible.Contains("Sentinella") AndAlso Not visible.Contains(B64(Secret).Substring(4, 16)) AndAlso Not joined.Contains("@") AndAlso Not joined.Contains(good) AndAlso Not joined.Contains("dpapi-v2"), "L1 password, biglietto e indirizzi fuori da registro e database")
    End Sub

    ' Colonne assenti: il sito nuovo pubblicato prima dello script.
    Private Sub RunWithoutColumns()
        Dim mail As New FakeMail() With {.Accepts = Secret}
        Dim scope As New EmailSealedCredentialScope(LabSchema, ShopA, "TRANSACTIONAL", "nuovo.negozio.example", 465, EmailSecurityMode.ImplicitTls, "u@example.invalid")
        Exec("UPDATE aziende_email_transport SET ProviderKind='ARUBA',Host='nuovo.negozio.example',Port=465,SecurityMode='IMPLICIT_TLS',AuthenticationMode='PASSWORD',Username='u@example.invalid',FromAddress='u@example.invalid',FromDisplayName='n',Enabled=1," &
             "VerificationStatus='VERIFIED',LastVerifiedAtUtc=UTC_TIMESTAMP(6),LastVerificationCode='X',CredentialReference='" & EmailSealedCredential.Seal(Encoding.UTF8.GetBytes(Secret), scope) & "' WHERE AziendeId=" & ShopA)
        Check(Order(mail, ShopA).Status = EmailTransportOperationStatus.Succeeded AndAlso mail.SentTo.Count = 1, "N1 senza le colonne nuove le e-mail partono")
        Check(Ask(mail, ShopA, "azione=verifica&biglietto=" & New String("a"c, 64)) = "non_pronto", "N2 senza le colonne nuove il pannello risponde non pronto")
    End Sub

    Private Sub Clean()
        Exec("DELETE FROM aziende_email_transport WHERE AziendeId IN (" & ShopA & "," & ShopB & ")")
        Exec("DELETE FROM aziende WHERE id IN (" & ShopA & "," & ShopB & ")")
    End Sub

    Function Main(ByVal args As String()) As Integer
        Try
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1"
            csb.Port = 13317UI
            csb.Database = LabSchema
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Pass" & "word") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.SslMode = MySqlSslMode.Required
            csb.TlsVersion = "Tls12"
            csb.ConnectionTimeout = 8UI
            csb.Pooling = False
            cs = csb.ConnectionString
            db = New MySqlConnection(cs)
            db.Open()
            If Scalar("SELECT @@server_uuid") <> LabUuid OrElse Scalar("SELECT DATABASE()") <> LabSchema Then
                Console.WriteLine("HARNESS_ERROR not the LAB")
                Return 2
            End If
            Dim others As String = "SELECT IFNULL(SHA2(GROUP_CONCAT(CONCAT_WS('|',AziendeId," & ConfigColumns & ",UpdatedAtUtc) ORDER BY AziendeId),256),'-') FROM aziende_email_transport WHERE AziendeId NOT IN (" & ShopA & "," & ShopB & ")"
            Dim before As String = Scalar(others)
            Clean()
            Try
                For Each shop As Integer In New Integer() {ShopA, ShopB}
                    Exec("DROP TEMPORARY TABLE IF EXISTS ks_shop_copy")
                    Exec("CREATE TEMPORARY TABLE ks_shop_copy AS SELECT * FROM aziende ORDER BY id LIMIT 1")
                    Exec("UPDATE ks_shop_copy SET id=" & shop & ",url1='posta-" & shop & ".example.invalid',url2=''")
                    Exec("INSERT INTO aziende SELECT * FROM ks_shop_copy")
                    Exec("INSERT INTO aziende_email_transport (AziendeId,Purpose,ProviderKind,Host,Port,SecurityMode,AuthenticationMode,Username,CredentialReference,FromAddress,FromDisplayName) VALUES (" & shop & ",'TRANSACTIONAL','','',0,'','','','DA_INSERIRE','','')")
                Next
                If args.Length > 0 AndAlso args(0) = "senza-colonne" Then RunWithoutColumns() Else Run()
            Finally
                Clean()
                Check(Scalar(others) = before AndAlso Scalar("SELECT COUNT(*) FROM aziende WHERE id>=990001") = "0", "Z1 negozi di prova cancellati, gli altri identici")
                db.Close()
            End Try
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & " " & Regex.Replace(ex.Message, "[\r\n]+", " "))
            Return 2
        End Try
        Console.WriteLine("SHOP_MAILBOX_LAB total=" & total & " FAIL=" & failed)
        Return If(failed = 0, 0, 1)
    End Function
End Module
