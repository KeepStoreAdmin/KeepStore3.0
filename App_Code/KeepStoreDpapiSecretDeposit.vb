Option Strict On
Option Explicit On

Imports System
Imports System.Security.Cryptography
Imports System.Text
Imports System.Text.RegularExpressions

' DPAPI-SECRET-CORE-1A. Nucleo comune del deposito protetto dei segreti riutilizzabili (stato CURRENT dello standard dei segreti: DPAPI LocalMachine; TARGET KSAES2 non
' ancora specificato). SOLO la parte crittografica: dominio (header di 8 byte ASCII + etichetta versionata), entropia, protezione e lettura dell'envelope. Percorsi, radice,
' file, ambito e codici di esito restano a ogni deposito (es. App_Code\EmailCredentialStore.vb), che deve tradurre gli esiti di questo nucleo senza cambiarne le precedenze.
' Separazione di dominio: entropia = SHA256(UTF8(etichetta & "|" & contesto)); l'etichetta non puo contenere "|", quindi la prima "|" separa sempre etichetta e contesto in
' modo univoco. Il contesto si usa COSI COM'E (nessuna normalizzazione): per l'e-mail e il riferimento grezzo, come nel formato storico. Un dominio nuovo si crea solo qui.
Public NotInheritable Class KeepStoreDpapiSecretDomain
    Private Shared ReadOnly LabelPattern As New Regex("^KeepStore(\.[A-Za-z0-9]+)+\.v[0-9]+\z", RegexOptions.CultureInvariant)

    Private ReadOnly _header As Byte()
    Private ReadOnly _label As String

    Private Sub New(ByVal header As Byte(), ByVal label As String)
        _header = header
        _label = label
    End Sub

    ' Una copia: chi la modifica non cambia il dominio.
    Public ReadOnly Property Header As Byte()
        Get
            Return DirectCast(_header.Clone(), Byte())
        End Get
    End Property

    Public ReadOnly Property Label As String
        Get
            Return _label
        End Get
    End Property

    ' Il formato storico delle credenziali e-mail (header KSEMAIL1, etichetta KeepStore.EmailCredential.v1): non cambiare, gli envelope gia scritti non si leggerebbero piu.
    Friend Shared Function ForEmailCredential() As KeepStoreDpapiSecretDomain
        Return Create("KSEMAIL1", "KeepStore.EmailCredential.v1")
    End Function

    ' SITE-EMAIL-PANEL-1A: password della casella del negozio scritta dal gestionale e conservata gia cifrata nel database (App_Code\EmailCredentialStore.vb, EmailSealedCredential).
    Friend Shared Function ForShopMailboxPassword() As KeepStoreDpapiSecretDomain
        Return Create("KSEMAIL2", "KeepStore.EmailCredential.v2")
    End Function

    ' META-CAPI-1B: token della Conversions API di Meta per azienda e pixel (contesto <identita database>|<azienda>|<pixel>, App_Code\KeepStoreMetaConversions.vb).
    Friend Shared Function ForMetaConversionsToken() As KeepStoreDpapiSecretDomain
        Return Create("KSMCAPI1", "KeepStore.MetaConversionsToken.v1")
    End Function

    ' Header di esattamente 8 caratteri ASCII stampabili, etichetta KeepStore.<parti>.v<numero>. Altrimenti ArgumentException.
    Friend Shared Function Create(ByVal header As String, ByVal label As String) As KeepStoreDpapiSecretDomain
        If header Is Nothing OrElse header.Length <> 8 Then Throw New ArgumentException("DPAPI_DOMAIN_HEADER_INVALID", "header")
        For Each ch As Char In header
            If AscW(ch) < 33 OrElse AscW(ch) > 126 Then Throw New ArgumentException("DPAPI_DOMAIN_HEADER_INVALID", "header")
        Next
        If label Is Nothing OrElse Not LabelPattern.IsMatch(label) Then Throw New ArgumentException("DPAPI_DOMAIN_LABEL_INVALID", "label")
        Return New KeepStoreDpapiSecretDomain(Encoding.ASCII.GetBytes(header), label)
    End Function
End Class

Public Enum KeepStoreDpapiUnprotectStatus
    Ok = 0
    FormatInvalid = 1
    DpapiInvalid = 2
    PayloadInvalid = 3
End Enum

Public NotInheritable Class KeepStoreDpapiSecretDeposit
    Private Sub New()
    End Sub

    Friend Shared Function ComputeEntropy(ByVal domain As KeepStoreDpapiSecretDomain, ByVal context As String) As Byte()
        If domain Is Nothing Then Throw New ArgumentNullException("domain")
        Using digest As SHA256 = SHA256.Create()
            Return digest.ComputeHash(Encoding.UTF8.GetBytes(domain.Label & "|" & Convert.ToString(context)))
        End Using
    End Function

    ' L'envelope (header + blob DPAPI LocalMachine). Segreto vuoto o assente: ArgumentException. I byte intermedi si azzerano.
    Friend Shared Function Protect(ByVal domain As KeepStoreDpapiSecretDomain, ByVal secretBytes As Byte(), ByVal context As String) As Byte()
        If domain Is Nothing Then Throw New ArgumentNullException("domain")
        If secretBytes Is Nothing OrElse secretBytes.Length = 0 Then Throw New ArgumentException("DPAPI_SECRET_REQUIRED", "secretBytes")
        Dim header As Byte() = domain.Header
        Dim protectedBytes As Byte() = ProtectedData.Protect(secretBytes, ComputeEntropy(domain, context), DataProtectionScope.LocalMachine)
        Try
            Dim envelope(header.Length + protectedBytes.Length - 1) As Byte
            Buffer.BlockCopy(header, 0, envelope, 0, header.Length)
            Buffer.BlockCopy(protectedBytes, 0, envelope, header.Length, protectedBytes.Length)
            Return envelope
        Finally
            Array.Clear(protectedBytes, 0, protectedBytes.Length)
        End Try
    End Function

    ' Esito e, solo con Ok, i byte in chiaro in un buffer NUOVO che appartiene al chiamante (che lo azzera). Ordine fisso: lunghezza (non oltre l'header) e header -> formato
    ' non valido; DPAPI -> non valido; payload vuoto o con byte 0 -> non valido. Cattura SOLO CryptographicException: ogni altra eccezione sale al deposito, che la traduce.
    Friend Shared Function Unprotect(ByVal domain As KeepStoreDpapiSecretDomain, ByVal envelope As Byte(), ByVal context As String, ByRef clearBytes As Byte()) As KeepStoreDpapiUnprotectStatus
        clearBytes = Nothing
        If domain Is Nothing Then Throw New ArgumentNullException("domain")
        Dim header As Byte() = domain.Header
        If envelope Is Nothing OrElse envelope.Length <= header.Length OrElse Not StartsWithHeader(envelope, header) Then Return KeepStoreDpapiUnprotectStatus.FormatInvalid

        Dim protectedBytes(envelope.Length - header.Length - 1) As Byte
        Dim clear As Byte() = Nothing
        Try
            Buffer.BlockCopy(envelope, header.Length, protectedBytes, 0, protectedBytes.Length)
            Try
                clear = ProtectedData.Unprotect(protectedBytes, ComputeEntropy(domain, context), DataProtectionScope.LocalMachine)
            Catch ex As CryptographicException
                Return KeepStoreDpapiUnprotectStatus.DpapiInvalid
            End Try
            If clear Is Nothing OrElse clear.Length = 0 OrElse Array.IndexOf(clear, CByte(0)) >= 0 Then Return KeepStoreDpapiUnprotectStatus.PayloadInvalid
            clearBytes = DirectCast(clear.Clone(), Byte())
            Return KeepStoreDpapiUnprotectStatus.Ok
        Finally
            Array.Clear(protectedBytes, 0, protectedBytes.Length)
            If clear IsNot Nothing Then Array.Clear(clear, 0, clear.Length)
        End Try
    End Function

    Private Shared Function StartsWithHeader(ByVal envelope As Byte(), ByVal header As Byte()) As Boolean
        For index As Integer = 0 To header.Length - 1
            If envelope(index) <> header(index) Then Return False
        Next
        Return True
    End Function
End Class
