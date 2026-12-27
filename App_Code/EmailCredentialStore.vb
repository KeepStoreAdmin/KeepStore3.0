Imports System
Imports System.Globalization
Imports System.IO
Imports System.Security.Cryptography
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

Public NotInheritable Class EmailCredentialReadResult
    Implements IDisposable

    Private _secretBytes As Byte()
    Public Property State As EmailCredentialState
    Public Property Code As String

    Friend Sub SetSecret(ByVal value As Byte())
        If value Is Nothing Then Return
        _secretBytes = DirectCast(value.Clone(), Byte())
    End Sub

    Friend Function UseSecret(Of TResult)(ByVal callback As Func(Of String, TResult)) As TResult
        If State <> EmailCredentialState.Found OrElse _secretBytes Is Nothing OrElse callback Is Nothing Then
            Throw New InvalidOperationException("EMAIL_CREDENTIAL_NOT_AVAILABLE")
        End If

        Dim secret As String = Encoding.UTF8.GetString(_secretBytes)
        Try
            Return callback(secret)
        Finally
            secret = Nothing
        End Try
    End Function

    Public Sub Dispose() Implements IDisposable.Dispose
        If _secretBytes IsNot Nothing Then
            Array.Clear(_secretBytes, 0, _secretBytes.Length)
            _secretBytes = Nothing
        End If
    End Sub
End Class

Public Interface IEmailCredentialStore
    Function Read(ByVal credentialReference As String,
                  ByVal databaseIdentity As String,
                  ByVal aziendaId As Integer,
                  ByVal purpose As String) As EmailCredentialReadResult
End Interface

Friend NotInheritable Class EmailCredentialReferenceParts
    Public Property DatabaseIdentity As String
    Public Property AziendaId As Integer
    Public Property Purpose As String
    Public Property Token As String
End Class

Public NotInheritable Class DpapiEmailCredentialStore
    Implements IEmailCredentialStore

    Public Const DefaultRoot As String = "C:\ProgramData\KeepStore\EmailCredentials"
    Private Const ReferencePrefix As String = "dpapi-v1"
    ' DPAPI-SECRET-CORE-1A: la crittografia (header, entropia, DPAPI LocalMachine del dominio e-mail) e nel nucleo comune App_Code\KeepStoreDpapiSecretDeposit.vb; qui restano
    ' riferimento, ambito, radice, percorso, file e codici di esito, con le stesse precedenze di prima.
    Private Shared ReadOnly EmailDomain As KeepStoreDpapiSecretDomain = KeepStoreDpapiSecretDomain.ForEmailCredential()
    Private Shared ReadOnly ReferencePattern As New Regex("^dpapi-v1:([0-9a-f]{64}):([1-9][0-9]{0,9}):(TRANSACTIONAL|MARKETING):([0-9a-f]{32})$", RegexOptions.CultureInvariant Or RegexOptions.Compiled)

    Private ReadOnly _rootPath As String
    Private ReadOnly _webRootPath As String

    Public Sub New()
        Me.New(DefaultRoot)
    End Sub

    Public Sub New(ByVal rootPath As String)
        Me.New(rootPath, Convert.ToString(HttpRuntime.AppDomainAppPath))
    End Sub

    Friend Sub New(ByVal rootPath As String, ByVal webRootPath As String)
        If String.IsNullOrWhiteSpace(rootPath) Then Throw New ArgumentException("EMAIL_CREDENTIAL_ROOT_REQUIRED", "rootPath")
        _rootPath = Path.GetFullPath(rootPath)
        _webRootPath = Convert.ToString(webRootPath)
    End Sub

    Public Function Read(ByVal credentialReference As String,
                         ByVal databaseIdentity As String,
                         ByVal aziendaId As Integer,
                         ByVal purpose As String) As EmailCredentialReadResult Implements IEmailCredentialStore.Read
        Dim result As New EmailCredentialReadResult()
        Dim parts As EmailCredentialReferenceParts = Nothing
        If Not TryParseReference(credentialReference, parts) Then
            result.State = EmailCredentialState.Invalid
            result.Code = "CREDENTIAL_REFERENCE_INVALID"
            Return result
        End If

        If Not String.Equals(parts.DatabaseIdentity, Convert.ToString(databaseIdentity).Trim().ToLowerInvariant(), StringComparison.Ordinal) OrElse
           parts.AziendaId <> aziendaId OrElse
           Not String.Equals(parts.Purpose, Convert.ToString(purpose).Trim().ToUpperInvariant(), StringComparison.Ordinal) Then
            result.State = EmailCredentialState.Invalid
            result.Code = "CREDENTIAL_SCOPE_MISMATCH"
            Return result
        End If

        If Not IsRootOutsideWebApplication(_rootPath, _webRootPath) Then
            result.State = EmailCredentialState.Unavailable
            result.Code = "CREDENTIAL_ROOT_NOT_EXTERNAL"
            Return result
        End If

        Dim credentialPath As String
        Try
            credentialPath = BuildCredentialPath(_rootPath, parts)
        Catch
            result.State = EmailCredentialState.Invalid
            result.Code = "CREDENTIAL_PATH_INVALID"
            Return result
        End Try

        If Not File.Exists(credentialPath) Then
            result.State = EmailCredentialState.Missing
            result.Code = "CREDENTIAL_FILE_MISSING"
            Return result
        End If

        Dim clearBytes As Byte() = Nothing
        Try
            Dim envelope As Byte() = File.ReadAllBytes(credentialPath)
            ' Il riferimento si passa grezzo, come nel formato storico (nessun Trim: un riferimento con spazi supera il parser ma non DPAPI).
            Dim status As KeepStoreDpapiUnprotectStatus = KeepStoreDpapiSecretDeposit.Unprotect(EmailDomain, envelope, Convert.ToString(credentialReference), clearBytes)
            If status = KeepStoreDpapiUnprotectStatus.FormatInvalid Then
                result.State = EmailCredentialState.Invalid
                result.Code = "CREDENTIAL_FORMAT_INVALID"
                Return result
            End If
            If status = KeepStoreDpapiUnprotectStatus.DpapiInvalid Then
                result.State = EmailCredentialState.Invalid
                result.Code = "CREDENTIAL_DPAPI_INVALID"
                Return result
            End If
            If status <> KeepStoreDpapiUnprotectStatus.Ok OrElse clearBytes Is Nothing Then
                result.State = EmailCredentialState.Invalid
                result.Code = "CREDENTIAL_PAYLOAD_INVALID"
                Return result
            End If

            result.State = EmailCredentialState.Found
            result.Code = "CREDENTIAL_FOUND"
            result.SetSecret(clearBytes)
            Return result
        Catch ex As CryptographicException
            result.State = EmailCredentialState.Invalid
            result.Code = "CREDENTIAL_DPAPI_INVALID"
            Return result
        Catch ex As UnauthorizedAccessException
            result.State = EmailCredentialState.Unavailable
            result.Code = "CREDENTIAL_ACCESS_DENIED"
            Return result
        Catch ex As IOException
            result.State = EmailCredentialState.Unavailable
            result.Code = "CREDENTIAL_IO_UNAVAILABLE"
            Return result
        Catch
            result.State = EmailCredentialState.Unavailable
            result.Code = "CREDENTIAL_UNAVAILABLE"
            Return result
        Finally
            If clearBytes IsNot Nothing Then Array.Clear(clearBytes, 0, clearBytes.Length)
        End Try
    End Function

    Friend Shared Function CreateReference(ByVal databaseIdentity As String,
                                           ByVal aziendaId As Integer,
                                           ByVal purpose As String,
                                           ByVal token As String) As String
        Return ReferencePrefix & ":" & Convert.ToString(databaseIdentity).Trim().ToLowerInvariant() & ":" &
               aziendaId.ToString(CultureInfo.InvariantCulture) & ":" &
               Convert.ToString(purpose).Trim().ToUpperInvariant() & ":" &
               Convert.ToString(token).Trim().ToLowerInvariant()
    End Function

    Friend Shared Function ProtectForFixture(ByVal secretBytes As Byte(),
                                             ByVal credentialReference As String) As Byte()
        If secretBytes Is Nothing OrElse secretBytes.Length = 0 Then Throw New ArgumentException("EMAIL_CREDENTIAL_SECRET_REQUIRED", "secretBytes")
        Return KeepStoreDpapiSecretDeposit.Protect(EmailDomain, secretBytes, credentialReference)
    End Function

    Friend Shared Function TryParseReference(ByVal value As String,
                                             ByRef parts As EmailCredentialReferenceParts) As Boolean
        parts = Nothing
        Dim match As Match = ReferencePattern.Match(Convert.ToString(value).Trim())
        If Not match.Success Then Return False

        Dim parsedAziendaId As Integer
        If Not Integer.TryParse(match.Groups(2).Value, NumberStyles.None, CultureInfo.InvariantCulture, parsedAziendaId) OrElse parsedAziendaId <= 0 Then Return False

        parts = New EmailCredentialReferenceParts() With {
            .DatabaseIdentity = match.Groups(1).Value,
            .AziendaId = parsedAziendaId,
            .Purpose = match.Groups(3).Value,
            .Token = match.Groups(4).Value
        }
        Return True
    End Function

    Friend Shared Function BuildCredentialPath(ByVal rootPath As String,
                                               ByVal parts As EmailCredentialReferenceParts) As String
        If parts Is Nothing Then Throw New ArgumentNullException("parts")
        Dim rootFull As String = Path.GetFullPath(rootPath).TrimEnd(Path.DirectorySeparatorChar) & Path.DirectorySeparatorChar
        Dim candidate As String = Path.GetFullPath(Path.Combine(rootFull,
                                                                parts.DatabaseIdentity,
                                                                parts.AziendaId.ToString(CultureInfo.InvariantCulture),
                                                                parts.Purpose,
                                                                parts.Token & ".bin"))
        If Not candidate.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase) Then Throw New InvalidOperationException("EMAIL_CREDENTIAL_PATH_ESCAPE")
        Return candidate
    End Function

    Private Shared Function IsRootOutsideWebApplication(ByVal rootPath As String,
                                                        ByVal webRootPath As String) As Boolean
        Try
            Dim webRoot As String = Convert.ToString(webRootPath)
            If String.IsNullOrWhiteSpace(webRoot) Then Return True
            Dim webFull As String = Path.GetFullPath(webRoot).TrimEnd(Path.DirectorySeparatorChar) & Path.DirectorySeparatorChar
            Dim rootFull As String = Path.GetFullPath(rootPath).TrimEnd(Path.DirectorySeparatorChar) & Path.DirectorySeparatorChar
            Return Not rootFull.StartsWith(webFull, StringComparison.OrdinalIgnoreCase)
        Catch
            Return False
        End Try
    End Function
End Class

' SITE-EMAIL-PANEL-1A. A chi appartiene la password: nome del database (NON indirizzo ne porta, cosi uno spostamento non ferma le e-mail), azienda, scopo e la casella
' precisa (server, porta, protezione, utente). Chi cambia uno di questi dati nel database ottiene una password che non si apre, mai una spedizione altrove.
' I valori si normalizzano SOLO qui: chi salva scrive nel database quelli di queste proprieta.
Public NotInheritable Class EmailSealedCredentialScope
    Private ReadOnly _database As String
    Private ReadOnly _aziendaId As Integer
    Private ReadOnly _purpose As String
    Private ReadOnly _host As String
    Private ReadOnly _port As Integer
    Private ReadOnly _securityMode As EmailSecurityMode
    Private ReadOnly _username As String

    Public Sub New(ByVal databaseName As String, ByVal aziendaId As Integer, ByVal purpose As String, ByVal host As String,
                   ByVal port As Integer, ByVal securityMode As EmailSecurityMode, ByVal username As String)
        _database = Clean(databaseName).ToLowerInvariant()
        _aziendaId = aziendaId
        _purpose = Clean(purpose).ToUpperInvariant()
        _host = Clean(host).ToLowerInvariant()
        _port = port
        _securityMode = securityMode
        _username = Clean(username)
    End Sub

    Public ReadOnly Property Host As String
        Get
            Return _host
        End Get
    End Property

    Public ReadOnly Property Username As String
        Get
            Return _username
        End Get
    End Property

    Public ReadOnly Property IsComplete As Boolean
        Get
            Return _database.Length > 0 AndAlso _aziendaId > 0 AndAlso _purpose.Length > 0 AndAlso _host.Length > 0 AndAlso _port > 0 AndAlso _username.Length > 0
        End Get
    End Property

    ' Ogni campo ha davanti la sua lunghezza: due casi diversi non danno mai lo stesso testo.
    Friend Function Context() As String
        Dim text As New StringBuilder()
        For Each part As String In New String() {_database, _aziendaId.ToString(CultureInfo.InvariantCulture), _purpose, _host,
                                                 _port.ToString(CultureInfo.InvariantCulture), _securityMode.ToString(), _username}
            text.Append(part.Length.ToString(CultureInfo.InvariantCulture)).Append(":"c).Append(part)
        Next
        Return text.ToString()
    End Function

    Private Shared Function Clean(ByVal value As String) As String
        Return If(value, String.Empty).Trim()
    End Function
End Class

' Il formato dpapi-v2: la password cifrata sta nel riferimento stesso (colonna CredentialReference), senza file sul server. Nessun ripiego verso dpapi-v1.
Public NotInheritable Class EmailSealedCredential
    Public Const MaximumReferenceLength As Integer = 512
    Public Const MaximumSecretBytes As Integer = 128
    Private Const Prefix As String = "dpapi-v2:"
    Private Shared ReadOnly SealedDomain As KeepStoreDpapiSecretDomain = KeepStoreDpapiSecretDomain.ForShopMailboxPassword()
    Private Shared ReadOnly SealedPattern As New Regex("^dpapi-v2:[A-Za-z0-9+/]{40,500}={0,2}\z", RegexOptions.CultureInvariant Or RegexOptions.Compiled)

    Private Sub New()
    End Sub

    Public Shared Function IsSealed(ByVal reference As String) As Boolean
        Return reference IsNot Nothing AndAlso reference.Length <= MaximumReferenceLength AndAlso SealedPattern.IsMatch(reference)
    End Function

    Friend Shared Function Seal(ByVal secretBytes As Byte(), ByVal scope As EmailSealedCredentialScope) As String
        If scope Is Nothing OrElse Not scope.IsComplete Then Throw New ArgumentException("EMAIL_CREDENTIAL_SCOPE_REQUIRED", "scope")
        If secretBytes Is Nothing OrElse secretBytes.Length = 0 OrElse secretBytes.Length > MaximumSecretBytes Then Throw New ArgumentException("EMAIL_CREDENTIAL_SECRET_INVALID", "secretBytes")
        Dim reference As String = Prefix & Convert.ToBase64String(KeepStoreDpapiSecretDeposit.Protect(SealedDomain, secretBytes, scope.Context()))
        If Not IsSealed(reference) Then Throw New InvalidOperationException("EMAIL_CREDENTIAL_TOO_LONG")
        Return reference
    End Function

    Friend Shared Function Open(ByVal reference As String, ByVal scope As EmailSealedCredentialScope) As EmailCredentialReadResult
        Dim result As New EmailCredentialReadResult() With {.State = EmailCredentialState.Invalid, .Code = "CREDENTIAL_REFERENCE_INVALID"}
        If Not IsSealed(reference) OrElse scope Is Nothing OrElse Not scope.IsComplete Then Return result
        Dim clearBytes As Byte() = Nothing
        Try
            Select Case KeepStoreDpapiSecretDeposit.Unprotect(SealedDomain, Convert.FromBase64String(reference.Substring(Prefix.Length)), scope.Context(), clearBytes)
                Case KeepStoreDpapiUnprotectStatus.Ok
                    result.State = EmailCredentialState.Found
                    result.Code = "CREDENTIAL_FOUND"
                    result.SetSecret(clearBytes)
                Case KeepStoreDpapiUnprotectStatus.DpapiInvalid
                    result.Code = "CREDENTIAL_DPAPI_INVALID"
                Case KeepStoreDpapiUnprotectStatus.PayloadInvalid
                    result.Code = "CREDENTIAL_PAYLOAD_INVALID"
                Case Else
                    result.Code = "CREDENTIAL_FORMAT_INVALID"
            End Select
        Catch ex As FormatException
            result.Code = "CREDENTIAL_FORMAT_INVALID"
        Catch
            result.State = EmailCredentialState.Unavailable
            result.Code = "CREDENTIAL_UNAVAILABLE"
        Finally
            If clearBytes IsNot Nothing Then Array.Clear(clearBytes, 0, clearBytes.Length)
        End Try
        Return result
    End Function
End Class
