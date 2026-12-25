Imports System
Imports System.Configuration
Imports System.IO
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

' UTENTI-INVITO-ACCESSO-1A: /invito-accesso.ashx, chiamato dal gestionale. Solo POST in HTTPS, senza sessione. L'azienda e quella dell'host, mai dalla richiesta;
' chi chiama dimostra di essere il gestionale con il biglietto che ha appena scritto nel database (KeepStoreAccessInvite). Risponde sempre {"esito":"..."}.
Public Class KeepStoreAccessInviteHandler
    Implements IHttpHandler

    Private Const MaximumBodyBytes As Integer = 160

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
        Dim outcome As String = KeepStoreAccessInvite.ResultError
        Try
            outcome = SendInvite(context)
        Catch ex As Exception
            KeepStoreLog.Error("invito-accesso", "result=errore code=" & ex.GetType().Name, Nothing, context)
        End Try
        context.Response.ContentType = "application/json"
        context.Response.ContentEncoding = Encoding.UTF8
        context.Response.Write("{""esito"":""" & outcome & """}")
    End Sub

    Private Shared Function SendInvite(ByVal context As HttpContext) As String
        Dim request As HttpRequest = context.Request
        If request.QueryString.Count <> 0 OrElse Not IsHttps(request) Then Return KeepStoreAccessInvite.ResultInvalid
        Dim ticket As String = Nothing
        Dim recipientHash As String = Nothing
        If Not KeepStoreAccessInvite.TryParseBody(ReadBody(request), ticket, recipientHash) Then Return KeepStoreAccessInvite.ResultInvalid
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return KeepStoreAccessInvite.ResultInvalid

        Dim brand As New KeepStoreEmailBrandInfo()
        brand.CompanyName = tenant.CompanyName
        brand.SupportEmail = tenant.SupportEmail
        brand.Phone = tenant.SupportPhone
        brand.SiteUrl = tenant.CanonicalBaseUrl
        brand.LogoWeb = tenant.LogoFileName
        ' Senza pool: PasswordResetTokenIssuance.TryIssue cambia l'attesa dei blocchi di questa connessione.
        Using conn As New MySqlConnection(KeepStoreEmailUniqueness.WithoutPooling(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString))
            conn.Open()
            Return KeepStoreAccessInvite.Send(conn, tenant.CompanyId, ticket, recipientHash, tenant.CanonicalBaseUrl, brand, New TenantEmailDeliveryService())
        End Using
    End Function

    ' Stessa regola di KeepStoreSecurity.RequireHttps (proxy davanti al sito).
    Private Shared Function IsHttps(ByVal request As HttpRequest) As Boolean
        Dim forwarded As String = request.Headers("X-Forwarded-Proto")
        If Not String.IsNullOrEmpty(forwarded) Then Return forwarded.Equals("https", StringComparison.OrdinalIgnoreCase)
        Return request.IsSecureConnection
    End Function

    Private Shared Function ReadBody(ByVal request As HttpRequest) As String
        If request.ContentLength <= 0 OrElse request.ContentLength > MaximumBodyBytes Then Return String.Empty
        Dim buffer(MaximumBodyBytes - 1) As Byte
        Dim total As Integer = 0
        Dim stream As Stream = request.InputStream
        While total < buffer.Length
            Dim count As Integer = stream.Read(buffer, total, buffer.Length - total)
            If count <= 0 Then Exit While
            total += count
        End While
        Return Encoding.ASCII.GetString(buffer, 0, total)
    End Function
End Class
