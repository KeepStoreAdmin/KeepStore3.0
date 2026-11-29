Option Strict On
Option Explicit On

Imports System
Imports System.Text

' META-CAPI-1C. Ponte fra Tools\Set-KeepStoreMetaConversionsToken.ps1 e il lettore del sito (App_Code\KeepStoreMetaConversions.vb).
' Si compila in memoria INSIEME ai file di App_Code (nucleo DPAPI, CSP, consenso, pixel, Conversions): cosi formato, contesto, percorso, radice, connessione
' e regola del token sono quelli del sito, non una copia. Non restituisce mai il token: solo codici (FOUND, MISSING, INVALID, UNAVAILABLE) o l'envelope cifrato.
Public NotInheritable Class KeepStoreMetaConversionsTokenBridge
    Private Sub New()
    End Sub

    Public Shared Function DefaultRoot() As String
        Return KeepStoreMetaConversionsCredential.DefaultRoot
    End Function

    Public Shared Function ConnectionStringName() As String
        Return KeepStoreMetaConversionsCredential.ConnectionStringName
    End Function

    Public Shared Function IsValidPixelId(ByVal pixelId As String) As Boolean
        Return Not String.IsNullOrEmpty(pixelId) AndAlso KeepStoreMetaPixel.ParsePixelId(pixelId) = pixelId
    End Function

    Public Shared Function BuildPath(ByVal root As String, ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As String
        Return KeepStoreMetaConversionsCredential.BuildPath(root, databaseIdentity, companyId, pixelId)
    End Function

    ' I byte devono essere UTF-8 valido e rispettare la regola del lettore.
    Public Shared Function IsValidTokenBytes(ByVal tokenBytes As Byte()) As Boolean
        If tokenBytes Is Nothing OrElse tokenBytes.Length = 0 Then Return False
        Dim text As String
        Try
            text = New UTF8Encoding(False, True).GetString(tokenBytes)
        Catch ex As DecoderFallbackException
            Return False
        End Try
        Return KeepStoreMetaConversionsCredential.IsValidTokenText(text)
    End Function

    Public Shared Function Protect(ByVal tokenBytes As Byte(), ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As Byte()
        If Not IsValidTokenBytes(tokenBytes) Then Throw New ArgumentException("META_CAPI_TOKEN_INVALID")
        Return KeepStoreMetaConversionsCredential.ProtectBytes(tokenBytes, databaseIdentity, companyId, pixelId)
    End Function

    Public Shared Function CheckEnvelope(ByVal envelope As Byte(), ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As String
        Dim token As String = Nothing
        Dim state As MetaCapiTokenState = KeepStoreMetaConversionsCredential.CheckEnvelope(envelope, databaseIdentity, companyId, pixelId, token)
        token = Nothing
        Return StateCode(state)
    End Function

    Public Shared Function ReadState(ByVal root As String, ByVal webRoot As String, ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As String
        Dim token As String = Nothing
        Dim state As MetaCapiTokenState = KeepStoreMetaConversionsCredential.Read(root, webRoot, databaseIdentity, companyId, pixelId, token)
        token = Nothing
        Return StateCode(state)
    End Function

    Private Shared Function StateCode(ByVal state As MetaCapiTokenState) As String
        Select Case state
            Case MetaCapiTokenState.Found
                Return "FOUND"
            Case MetaCapiTokenState.Missing
                Return "MISSING"
            Case MetaCapiTokenState.Invalid
                Return "INVALID"
            Case Else
                Return "UNAVAILABLE"
        End Select
    End Function
End Class
