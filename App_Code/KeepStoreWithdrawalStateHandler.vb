Option Strict On
Option Explicit On

Imports System
Imports System.IO
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-STATE-EMAIL-1A: /posta-recessi.ashx, chiamato dal gestionale dopo il salvataggio di un reso. Solo POST in HTTPS; il corpo e il solo numero del reso.
' L'azienda e quella dell'host. Non serve un biglietto: si puo solo spedire quello che il negozio ha gia deciso nel database, una volta, all'indirizzo gia salvato.
Public Class KeepStoreWithdrawalStateHandler
    Implements IHttpHandler

    Private Const ReferenceLength As Integer = 13

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return False
        End Get
    End Property

    Public Sub ProcessRequest(ByVal context As HttpContext) Implements IHttpHandler.ProcessRequest
        context.Response.Cache.SetCacheability(HttpCacheability.NoCache)
        context.Response.Cache.SetNoStore()
        If Not String.Equals(context.Request.HttpMethod, "POST", StringComparison.Ordinal) Then
            context.Response.AppendHeader("Allow", "POST")
            context.Response.StatusCode = 405
            Return
        End If
        Dim outcome As String = KeepStoreWithdrawalStateEmail.ResultError
        Try
            outcome = Answer(context)
        Catch ex As Exception
            KeepStoreLog.Info("recesso-stato", "result=errore code=" & ex.GetType().Name, Nothing)
        End Try
        context.Response.ContentType = "application/json"
        context.Response.ContentEncoding = Encoding.UTF8
        context.Response.Write("{""esito"":""" & outcome & """}")
    End Sub

    Private Shared Function Answer(ByVal context As HttpContext) As String
        Dim request As HttpRequest = context.Request
        If request.QueryString.Count <> 0 OrElse Not IsHttps(request) Then Return KeepStoreWithdrawalStateEmail.ResultNothing
        ' Prima di prendere qualcosa: un sito di prova segnerebbe come inviata un'e-mail mai partita.
        If Not KeepStoreTestIsolation.NativeSmtpAllowed() Then Return KeepStoreWithdrawalStateEmail.ResultTestSite
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return KeepStoreWithdrawalStateEmail.ResultNothing
        Dim reference As String = ReadBody(request)
        If reference.Length = 0 Then Return KeepStoreWithdrawalStateEmail.ResultNothing
        Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
            Return KeepStoreWithdrawalStateEmail.Execute(connection, tenant.CompanyId, reference, Brand(context, tenant), New TenantEmailDeliveryService(), DateTime.UtcNow)
        End Using
    End Function

    ' Stessa regola di KeepStoreShopMailboxHandler (proxy davanti al sito).
    Private Shared Function IsHttps(ByVal request As HttpRequest) As Boolean
        Dim forwarded As String = request.Headers("X-Forwarded-Proto")
        If Not String.IsNullOrEmpty(forwarded) Then Return forwarded.Equals("https", StringComparison.OrdinalIgnoreCase)
        Return request.IsSecureConnection
    End Function

    Private Shared Function ReadBody(ByVal request As HttpRequest) As String
        If request.ContentLength <> ReferenceLength Then Return String.Empty
        Dim buffer(ReferenceLength - 1) As Byte
        Dim total As Integer = 0
        Dim stream As Stream = request.InputStream
        While total < ReferenceLength
            Dim read As Integer = stream.Read(buffer, total, ReferenceLength - total)
            If read <= 0 Then Return String.Empty
            total += read
        End While
        Return Encoding.ASCII.GetString(buffer)
    End Function

    Private Shared Function Brand(ByVal context As HttpContext, ByVal tenant As StorefrontSeoTenantIdentity) As KeepStoreEmailBrandInfo
        Dim logo As String = KeepStoreEmailLogo.SafeLogoFileName(tenant.LogoFileName)
        If Not File.Exists(context.Server.MapPath("~" & KeepStoreEmailLogo.LogoBasePath & logo)) Then logo = KeepStoreEmailLogo.SafeLogoFileName(String.Empty)
        Dim result As New KeepStoreEmailBrandInfo() With {
            .CompanyName = tenant.CompanyName, .SupportEmail = tenant.SupportEmail, .SiteUrl = StorefrontSeoTenantContext.BuildCanonicalUrl(context, "/"),
            .LogoWeb = logo, .AddressLine = KeepStoreWithdrawal.AddressOfCompany(tenant).Replace(vbLf, ", ")
        }
        If tenant.LegalProfile IsNot Nothing AndAlso tenant.LegalProfile.CompanyId = tenant.CompanyId Then result.VatNumber = tenant.LegalProfile.VatNumber
        Return result
    End Function
End Class
