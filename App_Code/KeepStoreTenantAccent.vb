Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Globalization
Imports System.Text.RegularExpressions
Imports System.Web

' SITE-TENANT-ACCENT-PER-SITE-1A. Colore di accento del negozio letto da appSettings.config, che vive solo sul server:
' copiare i file del sito non lo cambia piu. Il foglio tenant-accent.css resta il ripiego e ricava da --ks-accent tutti gli altri colori.
'   KeepStore.Theme.AccentColor                 colore del negozio, per esempio #1A2B3C
'   KeepStore.Theme.AccentColor.<id azienda>    colore di una sola azienda, per un sito con piu aziende
' Ordine: colore dell'azienda se valido, poi colore del negozio se valido, poi il foglio. Il tag va scritto dopo il foglio.
Public NotInheritable Class KeepStoreTenantAccent
    Private Const SettingName As String = "KeepStore.Theme.AccentColor"
    Private Shared ReadOnly HexColor As New Regex("\A#[0-9A-Fa-f]{6}\z", RegexOptions.CultureInvariant)

    Private Sub New()
    End Sub

    ' Azienda risolta per host, la stessa di data-ks-company. Azienda ignota o errore: nessun tag, colori del foglio.
    Public Shared Function StyleTag(ByVal context As HttpContext) As String
        Try
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
            If tenant Is Nothing Then Return String.Empty
            Return StyleTag(tenant.CompanyId)
        Catch
            Return String.Empty
        End Try
    End Function

    Public Shared Function StyleTag(ByVal companyId As Integer) As String
        If companyId <= 0 Then Return String.Empty
        Dim id As String = companyId.ToString(CultureInfo.InvariantCulture)
        Dim color As String = ReadColor(SettingName & "." & id)
        If color.Length = 0 Then color = ReadColor(SettingName)
        If color.Length = 0 Then Return String.Empty
        Return "<style>body[data-ks-company=""" & id & """]{--ks-accent:" & color & "}</style>"
    End Function

    ' Solo # e sei cifre esadecimali: ogni altro valore vale come assente e non arriva mai nella pagina.
    Private Shared Function ReadColor(ByVal key As String) As String
        Dim value As String = If(ConfigurationManager.AppSettings(key), String.Empty).Trim()
        If Not HexColor.IsMatch(value) Then Return String.Empty
        Return value.ToUpperInvariant()
    End Function
End Class
