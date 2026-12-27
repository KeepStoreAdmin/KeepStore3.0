Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-EMAIL-PANEL-1A. La casella che spedisce le e-mail del negozio, gestita dal gestionale (Pannello del sito, pagina E-mail) senza entrare sul server.
' Il gestionale lascia nella riga del negozio in aziende_email_transport l'impronta di un biglietto casuale (vale pochi minuti e per una sola azione) e chiama
' /posta-negozio.ashx. Azioni:
'   salva    prova la password contro il server di posta e SOLO se funziona scrive casella e password cifrata, tutto insieme;
'   verifica entra nella posta con la casella salvata, senza spedire;
'   prova    spedisce un messaggio fisso alla sola casella del negozio salvata.
' La password non torna mai indietro e non finisce nel registro. Dipendenze esplicite: la stessa classe si prova fuori dal sito con una posta finta.
Public NotInheritable Class KeepStoreShopMailbox
    ' Esiti: il gestionale li conosce per nome, non cambiarli da una parte sola.
    Public Const ResultSaved As String = "salvata"
    Public Const ResultVerified As String = "verificata"
    Public Const ResultSent As String = "spedita"
    Public Const ResultInvalid As String = "non_valido"
    Public Const ResultNotReady As String = "non_pronto"
    Public Const ResultTestSite As String = "solo_sito_vero"
    Public Const ResultBadData As String = "dati_non_validi"
    Public Const ResultSuperseded As String = "superato"
    Public Const ResultPasswordRefused As String = "password_rifiutata"
    Public Const ResultUnreachable As String = "posta_non_raggiungibile"
    Public Const ResultNotSecure As String = "connessione_non_sicura"
    Public Const ResultPasswordNeeded As String = "password_da_reinserire"
    Public Const ResultSwitchedOff As String = "posta_spenta"
    Public Const ResultNoShopMailbox As String = "casella_mancante"
    Public Const ResultNotSent As String = "non_spedita"
    Public Const ResultError As String = "errore"

    Public Const ActionSave As String = "salva"
    Public Const ActionVerify As String = "verifica"
    Public Const ActionTest As String = "prova"

    Public Const MaximumBodyLength As Integer = 4096
    Private Const Purpose As String = "TRANSACTIONAL"
    Private Const CandidateTimeoutSeconds As Integer = 10
    Private Const MaximumTicketMinutes As Integer = 10

    Private Shared ReadOnly HeadPattern As New Regex("\Aazione=(salva|verifica|prova)&biglietto=([0-9a-f]{64})(?:&(.+))?\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly FieldPattern As New Regex("\A([a-z]{4,10})=([A-Za-z0-9_-]{0,1400})\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly HostPattern As New Regex("\A(?=.{4,253}\z)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly LocalHostPattern As New Regex("\.(local|localhost|localdomain|internal|intranet|lan|home|corp|arpa)\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly SaveFields As String() = {"tipo", "server", "porta", "protezione", "utente", "password", "mittente", "nome", "casella"}
    ' Microsoft no: chiede un accesso (OAuth2) che il sito non ha.
    Private Shared ReadOnly Providers As String() = {"CUSTOM_SMTP", "ARUBA", "GOOGLE", "LIBERO", "VIRGILIO"}

    Private Sub New()
    End Sub

    ' L'impronta che il gestionale scrive in PanelTicketHash: il biglietto di un'azione non vale per un'altra.
    Public Shared Function TicketHash(ByVal action As String, ByVal ticket As String) As String
        Using sha As SHA256 = SHA256.Create()
            Return Hex(sha.ComputeHash(Encoding.UTF8.GetBytes(action & ":" & ticket)))
        End Using
    End Function

    ' connectionString: quella del sito. companyId: l'azienda dell'host, mai dalla richiesta.
    Public Shared Function Execute(ByVal connectionString As String, ByVal companyId As Integer, ByVal companyName As String, ByVal body As String,
                                   ByVal transport As MailKitEmailTransport, ByVal delivery As ITenantEmailDeliveryService) As String
        Dim action As String = "nessuna"
        Try
            Dim head As Match = HeadPattern.Match(If(body, String.Empty))
            If Not head.Success OrElse companyId <= 0 OrElse transport Is Nothing OrElse delivery Is Nothing Then Return Finish(action, ResultInvalid, "input")
            action = head.Groups(1).Value
            If (action = ActionSave) <> head.Groups(3).Success Then Return Finish(action, ResultInvalid, "input")

            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                Dim claim As String = NewClaim()
                If Not ClaimTicket(conn, companyId, TicketHash(action, head.Groups(2).Value), claim) Then Return Finish(action, ResultInvalid, "ticket")
                Select Case action
                    Case ActionSave
                        Return Save(conn, connectionString, companyId, head.Groups(3).Value, claim, transport)
                    Case ActionVerify
                        Return Verify(conn, connectionString, companyId, claim, transport)
                    Case Else
                        Return SendTest(conn, companyId, companyName, delivery)
                End Select
            End Using
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            Return Finish(action, ResultNotReady, "schema")
        Catch ex As Exception
            ' Mai il testo dell'eccezione: solo il tipo.
            Return Finish(action, ResultError, ex.GetType().Name)
        End Try
    End Function

    ' Un solo UPDATE consuma il biglietto e mette al suo posto un contrassegno senza scadenza: non si puo ripresentare, e chi salva dopo la prova scrive solo se e ancora il suo.
    Private Shared Function ClaimTicket(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal ticketHash As String, ByVal claim As String) As Boolean
        Using cmd As New MySqlCommand("UPDATE aziende_email_transport SET PanelTicketHash=@claim,PanelTicketExpiresAtUtc=NULL,UpdatedAtUtc=UpdatedAtUtc " &
                                      "WHERE AziendeId=@companyId AND Purpose=@purpose AND PanelTicketHash=@hash AND PanelTicketExpiresAtUtc>=UTC_TIMESTAMP(6) " &
                                      "AND PanelTicketExpiresAtUtc<=DATE_ADD(UTC_TIMESTAMP(6),INTERVAL @minutes MINUTE)", conn)
            AddOwner(cmd, companyId, claim)
            cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = ticketHash
            cmd.Parameters.Add("@minutes", MySqlDbType.Int32).Value = MaximumTicketMinutes
            Return cmd.ExecuteNonQuery() = 1
        End Using
    End Function

    Private Shared Function Save(ByVal conn As MySqlConnection, ByVal connectionString As String, ByVal companyId As Integer, ByVal fieldsText As String,
                                 ByVal claim As String, ByVal transport As MailKitEmailTransport) As String
        Dim secret As Byte() = Nothing
        Try
            Dim fields As Dictionary(Of String, Byte()) = ParseFields(fieldsText)
            If fields Is Nothing Then Return Finish(ActionSave, ResultBadData, "fields")
            secret = fields("password")
            Dim record As TenantEmailTransportProfileRecord = ReadRecord(fields, companyId)
            If record Is Nothing OrElse Not IsUsableSecret(secret) Then Return Finish(ActionSave, ResultBadData, "values")

            Dim scope As New EmailSealedCredentialScope(EmailDatabaseIdentityProvider.DatabaseName(connectionString), companyId, Purpose, record.Host, record.Port,
                                                        If(record.SecurityMode = "STARTTLS", EmailSecurityMode.StartTls, EmailSecurityMode.ImplicitTls), record.Username)
            record.Host = scope.Host
            record.Username = scope.Username
            Dim candidate As TenantEmailTransportProfile = TenantEmailTransportProfileResolver.BuildCandidate(record, String.Empty)
            If candidate Is Nothing Then Return Finish(ActionSave, ResultBadData, "profile")

            Dim check As EmailConnectionVerificationResult = transport.VerifyCandidate(candidate, secret)
            If check.Status <> EmailTransportOperationStatus.Succeeded Then Return Finish(ActionSave, ResultOf(check.ProfileState, check.FailureKind, ResultError), check.Code)

            Dim reference As String = EmailSealedCredential.Seal(secret, scope)
            Using reopened As EmailCredentialReadResult = EmailSealedCredential.Open(reference, scope)
                If reopened.State <> EmailCredentialState.Found Then Return Finish(ActionSave, ResultError, reopened.Code)
            End Using
            Return If(Store(conn, companyId, claim, record, reference, check.Code), Finish(ActionSave, ResultSaved, "ok"), Finish(ActionSave, ResultSuperseded, "claim"))
        Finally
            If secret IsNot Nothing Then Array.Clear(secret, 0, secret.Length)
        End Try
    End Function

    ' Enabled non si tocca: accendere o spegnere la posta e una scelta del pannello.
    Private Shared Function Store(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal claim As String, ByVal record As TenantEmailTransportProfileRecord,
                                  ByVal reference As String, ByVal code As String) As Boolean
        Using cmd As New MySqlCommand("UPDATE aziende_email_transport SET ProviderKind=@provider,Host=@host,Port=@port,SecurityMode=@security,AuthenticationMode=@authentication," &
                                      "Username=@username,CredentialReference=@reference,FromAddress=@from,FromDisplayName=@name,ReplyToAddress=@replyTo,EnvelopeFromAddress=NULL," &
                                      "TimeoutSeconds=30,VerificationStatus='VERIFIED',LastVerifiedAtUtc=UTC_TIMESTAMP(6),LastVerificationCode=@code,FailuresSinceLastSent=0,PanelTicketHash=NULL " &
                                      "WHERE AziendeId=@companyId AND Purpose=@purpose AND PanelTicketHash=@claim", conn)
            AddOwner(cmd, companyId, claim)
            cmd.Parameters.Add("@provider", MySqlDbType.VarChar, 32).Value = record.ProviderKind
            cmd.Parameters.Add("@host", MySqlDbType.VarChar, 253).Value = record.Host
            cmd.Parameters.Add("@port", MySqlDbType.Int32).Value = record.Port
            cmd.Parameters.Add("@security", MySqlDbType.VarChar, 24).Value = record.SecurityMode
            cmd.Parameters.Add("@authentication", MySqlDbType.VarChar, 24).Value = record.AuthenticationMode
            cmd.Parameters.Add("@username", MySqlDbType.VarChar, 254).Value = record.Username
            cmd.Parameters.Add("@reference", MySqlDbType.VarChar, 512).Value = reference
            cmd.Parameters.Add("@from", MySqlDbType.VarChar, 254).Value = record.FromAddress
            cmd.Parameters.Add("@name", MySqlDbType.VarChar, 255).Value = record.FromDisplayName
            cmd.Parameters.Add("@replyTo", MySqlDbType.VarChar, 254).Value = record.ReplyToAddress
            cmd.Parameters.Add("@code", MySqlDbType.VarChar, 64).Value = code
            Return cmd.ExecuteNonQuery() = 1
        End Using
    End Function

    Private Shared Function Verify(ByVal conn As MySqlConnection, ByVal connectionString As String, ByVal companyId As Integer, ByVal claim As String,
                                   ByVal transport As MailKitEmailTransport) As String
        Dim check As EmailConnectionVerificationResult = transport.VerifyConnection(connectionString, companyId, Purpose, String.Empty)
        If check.Status <> EmailTransportOperationStatus.Succeeded Then Return Finish(ActionVerify, ResultOf(check.ProfileState, check.FailureKind, ResultError), check.Code)
        Using cmd As New MySqlCommand("UPDATE aziende_email_transport SET VerificationStatus='VERIFIED',LastVerifiedAtUtc=UTC_TIMESTAMP(6),LastVerificationCode=@code,PanelTicketHash=NULL," &
                                      "UpdatedAtUtc=UpdatedAtUtc WHERE AziendeId=@companyId AND Purpose=@purpose AND PanelTicketHash=@claim", conn)
            AddOwner(cmd, companyId, claim)
            cmd.Parameters.Add("@code", MySqlDbType.VarChar, 64).Value = check.Code
            Return If(cmd.ExecuteNonQuery() = 1, Finish(ActionVerify, ResultVerified, "ok"), Finish(ActionVerify, ResultSuperseded, "claim"))
        End Using
    End Function

    Private Shared Function SendTest(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal companyName As String, ByVal delivery As ITenantEmailDeliveryService) As String
        Dim address As String
        Using cmd As New MySqlCommand("SELECT ReplyToAddress FROM aziende_email_transport WHERE AziendeId=@companyId AND Purpose=@purpose", conn)
            AddOwner(cmd, companyId, Nothing)
            address = Convert.ToString(cmd.ExecuteScalar(), CultureInfo.InvariantCulture).Trim()
        End Using
        If address.Length = 0 Then Return Finish(ActionTest, ResultNoShopMailbox, "reply-to")

        Dim shop As String = Regex.Replace(If(companyName, String.Empty), "\s+", " ").Trim()
        If shop.Length > 120 Then shop = shop.Substring(0, 120)
        Dim text As String = "Questa e una prova chiesta dal gestionale. Se la leggi, le e-mail del sito" & If(shop.Length = 0, "", " " & shop) & " partono."
        Dim result As EmailDeliveryResult = delivery.Deliver(New TenantEmailDeliveryRequest() With {
            .AziendaId = companyId, .Classification = "MAILBOX_TEST", .Subject = "Prova delle e-mail del sito" & If(shop.Length = 0, "", " " & shop),
            .PlainTextBody = text, .HtmlBody = "<p>" & HttpUtility.HtmlEncode(text) & "</p>",
            .ToRecipients = New List(Of TenantEmailRecipient) From {New TenantEmailRecipient() With {.Address = address, .DisplayName = shop}}})
        If result Is Nothing Then Return Finish(ActionTest, ResultNotSent, "null")
        If result.Status = EmailTransportOperationStatus.Succeeded Then Return Finish(ActionTest, ResultSent, "ok")
        Return Finish(ActionTest, ResultOf(result.ProfileState, result.FailureKind, ResultNotSent), result.Code)
    End Function

    Private Shared Function ResultOf(ByVal state As TenantEmailTransportProfileState, ByVal kind As EmailTransportFailureKind, ByVal otherwise As String) As String
        If state = TenantEmailTransportProfileState.Disabled OrElse state = TenantEmailTransportProfileState.NotConfigured Then Return ResultSwitchedOff
        If state = TenantEmailTransportProfileState.CredentialMissing Then Return ResultPasswordNeeded
        Select Case kind
            Case EmailTransportFailureKind.Credential
                Return ResultPasswordNeeded
            Case EmailTransportFailureKind.Authentication
                Return ResultPasswordRefused
            Case EmailTransportFailureKind.Dns, EmailTransportFailureKind.Tcp, EmailTransportFailureKind.Timeout
                Return ResultUnreachable
            Case EmailTransportFailureKind.Tls, EmailTransportFailureKind.Certificate, EmailTransportFailureKind.HostnameMismatch
                Return ResultNotSecure
        End Select
        Return otherwise
    End Function

    ' Tutti i campi, una volta sola, in base64url (UTF-8): i caratteri della password non si interpretano mai. Nothing = richiesta non valida.
    Private Shared Function ParseFields(ByVal text As String) As Dictionary(Of String, Byte())
        Dim fields As New Dictionary(Of String, Byte())(StringComparer.Ordinal)
        For Each piece As String In text.Split("&"c)
            Dim match As Match = FieldPattern.Match(piece)
            If Not match.Success OrElse Array.IndexOf(SaveFields, match.Groups(1).Value) < 0 OrElse fields.ContainsKey(match.Groups(1).Value) Then Return Nothing
            Dim encoded As String = match.Groups(2).Value.Replace("-"c, "+"c).Replace("_"c, "/"c)
            If encoded.Length Mod 4 = 1 Then Return Nothing
            Try
                fields.Add(match.Groups(1).Value, Convert.FromBase64String(encoded.PadRight(((encoded.Length + 3) \ 4) * 4, "="c)))
            Catch ex As FormatException
                Return Nothing
            End Try
        Next
        Return If(fields.Count = SaveFields.Length, fields, Nothing)
    End Function

    Private Shared Function ReadRecord(ByVal fields As Dictionary(Of String, Byte()), ByVal companyId As Integer) As TenantEmailTransportProfileRecord
        Dim values As New Dictionary(Of String, String)(StringComparer.Ordinal)
        For Each name As String In SaveFields
            If name = "password" Then Continue For
            Dim value As String
            Try
                value = New UTF8Encoding(False, True).GetString(fields(name)).Trim()
            Catch ex As ArgumentException
                Return Nothing
            End Try
            For Each ch As Char In value
                If Char.IsControl(ch) Then Return Nothing
            Next
            values.Add(name, value)
        Next
        Dim host As String = values("server").ToLowerInvariant()
        Dim port As Integer = If(values("porta") = "465", 465, If(values("porta") = "587", 587, 0))
        If Array.IndexOf(Providers, values("tipo")) < 0 OrElse port = 0 OrElse Not HostPattern.IsMatch(host) OrElse LocalHostPattern.IsMatch(host) OrElse
           values("casella").Length = 0 OrElse values("casella").Length > 254 OrElse values("mittente").Length > 254 Then Return Nothing
        ' EmailTransportId serve solo alle regole comuni: la riga si trova per azienda e scopo.
        Return New TenantEmailTransportProfileRecord() With {
            .EmailTransportId = 1, .AziendaId = companyId, .Purpose = Purpose, .ProviderKind = values("tipo"), .Host = host, .Port = port,
            .SecurityMode = values("protezione"), .AuthenticationMode = If(values("tipo") = "GOOGLE", "APP_PASSWORD", "PASSWORD"), .Username = values("utente"),
            .CredentialReference = "candidata", .FromAddress = values("mittente"), .FromDisplayName = values("nome"), .ReplyToAddress = values("casella"),
            .EnvelopeFromAddress = String.Empty, .TimeoutSeconds = CandidateTimeoutSeconds}
    End Function

    ' La password si usa com'e (spazi compresi): solo UTF-8 valido, senza caratteri di controllo.
    Private Shared Function IsUsableSecret(ByVal secret As Byte()) As Boolean
        If secret.Length = 0 OrElse secret.Length > EmailSealedCredential.MaximumSecretBytes Then Return False
        For Each item As Byte In secret
            If item < 32 OrElse item = 127 Then Return False
        Next
        Try
            Call New UTF8Encoding(False, True).GetCharCount(secret)
            Return True
        Catch ex As ArgumentException
            Return False
        End Try
    End Function

    Private Shared Sub AddOwner(ByVal cmd As MySqlCommand, ByVal companyId As Integer, ByVal claim As String)
        cmd.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
        cmd.Parameters.Add("@purpose", MySqlDbType.VarChar, 24).Value = Purpose
        If claim IsNot Nothing Then cmd.Parameters.Add("@claim", MySqlDbType.VarChar, 64).Value = claim
    End Sub

    Private Shared Function NewClaim() As String
        Dim bytes(31) As Byte
        Using random As RandomNumberGenerator = RandomNumberGenerator.Create()
            random.GetBytes(bytes)
        End Using
        Return Hex(bytes)
    End Function

    Private Shared Function Hex(ByVal bytes As Byte()) As String
        Return BitConverter.ToString(bytes).Replace("-", String.Empty).ToLowerInvariant()
    End Function

    Private Shared Function Finish(ByVal action As String, ByVal result As String, ByVal code As String) As String
        KeepStoreLog.Info("posta-negozio", "action=" & action & " result=" & result & " code=" & Regex.Replace(If(code, String.Empty), "[^A-Za-z0-9_-]", "_"), Nothing)
        Return result
    End Function
End Class
