Imports System
Imports System.Configuration
Imports System.IO
Imports System.Text
Imports System.Web

' SITE-EMAIL-PANEL-1A: /posta-negozio.ashx, chiamato dal gestionale. Solo POST in HTTPS, senza sessione e senza indirizzo con parametri. L'azienda e quella dell'host,
' mai dalla richiesta; chi chiama dimostra di essere il gestionale col biglietto appena scritto nel database (KeepStoreShopMailbox). Risponde sempre {"esito":"..."}.
Public Class KeepStoreShopMailboxHandler
    Implements IHttpHandler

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
        Dim outcome As String = KeepStoreShopMailbox.ResultError
        Try
            outcome = Answer(context)
        Catch ex As Exception
            KeepStoreLog.Info("posta-negozio", "result=errore code=" & ex.GetType().Name, Nothing)
        End Try
        context.Response.ContentType = "application/json"
        context.Response.ContentEncoding = Encoding.UTF8
        context.Response.Write("{""esito"":""" & outcome & """}")
    End Sub

    Private Shared Function Answer(ByVal context As HttpContext) As String
        Dim request As HttpRequest = context.Request
        If request.QueryString.Count <> 0 OrElse Not IsHttps(request) Then Return KeepStoreShopMailbox.ResultInvalid
        ' Un sito di prova non deve ne provare password vere ne dire che funzionano: si ferma prima di consumare il biglietto.
        If Not KeepStoreTestIsolation.NativeSmtpAllowed() Then Return KeepStoreShopMailbox.ResultTestSite
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return KeepStoreShopMailbox.ResultInvalid
        Return KeepStoreShopMailbox.Execute(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString, tenant.CompanyId, tenant.CompanyName,
                                            ReadBody(request), New MailKitEmailTransport(), New TenantEmailDeliveryService())
    End Function

    ' Stessa regola di KeepStoreSecurity.RequireHttps (proxy davanti al sito). La garanzia vera e nel gestionale, che chiama solo https con certificato valido.
    Private Shared Function IsHttps(ByVal request As HttpRequest) As Boolean
        Dim forwarded As String = request.Headers("X-Forwarded-Proto")
        If Not String.IsNullOrEmpty(forwarded) Then Return forwarded.Equals("https", StringComparison.OrdinalIgnoreCase)
        Return request.IsSecureConnection
    End Function

    ' Mai Request.Form: la password non passa dalla convalida di ASP.NET, che potrebbe riportarla in un errore.
    Private Shared Function ReadBody(ByVal request As HttpRequest) As String
        If request.ContentLength <= 0 OrElse request.ContentLength > KeepStoreShopMailbox.MaximumBodyLength Then Return String.Empty
        Dim buffer(KeepStoreShopMailbox.MaximumBodyLength - 1) As Byte
        Dim total As Integer = 0
        Dim stream As Stream = request.InputStream
        Try
            While total < buffer.Length
                Dim count As Integer = stream.Read(buffer, total, buffer.Length - total)
                If count <= 0 Then Exit While
                total += count
            End While
            Return Encoding.ASCII.GetString(buffer, 0, total)
        Finally
            Array.Clear(buffer, 0, buffer.Length)
        End Try
    End Function
End Class
