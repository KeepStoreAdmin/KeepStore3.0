Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Web
Imports System.Web.SessionState
Imports MySql.Data.MySqlClient

' SITE-BANNER-CLICK-1A (progetto BANNER-UNICO-1A): banner-click.ashx registra un click su un banner del sito nella tabella
' bannerv2_click (per banner e per giorno, nessun dato personale), con la routine BannerSitoClick, che conta solo i banner
' visibili dell'azienda indicata. La chiamata arriva da navigator.sendBeacon (js/banner-click.js): il cliente non aspetta
' nulla e il collegamento del banner resta un href normale. Solo POST; per il resto risponde sempre 204, anche quando non conta
' (provenienza diversa, sessione nuova, azienda dell'host diversa da quella della sessione, doppione, errore): il conteggio e
' un minimo indicativo e un errore non deve mai toccare la navigazione.
Public NotInheritable Class StorefrontBannerClickHandler
    Implements IHttpHandler, IReadOnlySessionState

    Private Shared ReadOnly Dedupe As New StorefrontBannerClickDedupe(TimeSpan.FromMinutes(30), 20000)
    Private Shared ReadOnly LogGate As New StorefrontBannerClickLogGate(TimeSpan.FromMinutes(10))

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
        Try
            RecordClick(context)
        Catch ex As Exception
            Report(ex, context)
        End Try
        context.Response.StatusCode = 204
    End Sub

    Private Shared Sub RecordClick(ByVal context As HttpContext)
        Dim request As HttpRequest = context.Request
        If request.QueryString.Count <> 0 OrElse Not request.IsSecureConnection Then Return
        If Not StorefrontBannerClickPolicy.IsSameOrigin(request.Headers("Sec-Fetch-Site"), request.Headers("Origin"), request.Url.Scheme, request.Url.Host, request.Url.Port) Then Return
        Dim bannerId As Integer
        If Not TryReadBannerId(request, bannerId) Then Return
        ' Azienda: quella dell'host, uguale a quella della sessione del negozio (la scrive Page.master); mai dalla richiesta.
        Dim session As HttpSessionState = context.Session
        If session Is Nothing OrElse session.IsNewSession Then Return
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return
        If StorefrontCommercialIsolationPolicy.PositiveInteger(session("AziendaID")) <> tenant.CompanyId Then Return
        Dim companyId As Integer = tenant.CompanyId
        Dim key As String = StorefrontBannerClickPolicy.DedupeKey(session.SessionID, companyId, bannerId)
        If Not Dedupe.TryClaim(key, DateTime.UtcNow) Then Return
        Try
            Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                Using command As New MySqlCommand("CALL BannerSitoClick(@id, @azienda)", connection)
                    command.Parameters.AddWithValue("@id", bannerId)
                    command.Parameters.AddWithValue("@azienda", companyId)
                    connection.Open()
                    command.ExecuteNonQuery()
                End Using
            End Using
        Catch
            Dedupe.Release(key)
            Throw
        End Try
    End Sub

    ' Corpo del beacon: "id=<numero>", modulo codificato, al massimo 64 byte (senza lunghezza dichiarata non conta).
    Private Shared Function TryReadBannerId(ByVal request As HttpRequest, ByRef bannerId As Integer) As Boolean
        bannerId = 0
        If Not StorefrontBannerClickPolicy.IsFormContentType(request.ContentType) Then Return False
        If request.ContentLength <= 0 OrElse request.ContentLength > StorefrontBannerClickPolicy.MaximumBodyBytes Then Return False
        Dim buffer(StorefrontBannerClickPolicy.MaximumBodyBytes) As Byte
        Dim total As Integer = 0
        Dim stream As Stream = request.InputStream
        While total < buffer.Length
            Dim count As Integer = stream.Read(buffer, total, buffer.Length - total)
            If count <= 0 Then Exit While
            total += count
        End While
        If total = 0 OrElse total > StorefrontBannerClickPolicy.MaximumBodyBytes Then Return False
        Return StorefrontBannerClickPolicy.TryParseBody(Encoding.ASCII.GetString(buffer, 0, total), bannerId)
    End Function

    ' Solo il tipo e il numero dell'errore (il messaggio di MySQL contiene account e schema), lo stesso una volta ogni 10 minuti.
    Private Shared Sub Report(ByVal ex As Exception, ByVal context As HttpContext)
        Try
            Dim errorType As String = ex.GetType().Name
            Dim mysqlError As MySqlException = TryCast(ex, MySqlException)
            If mysqlError IsNot Nothing Then errorType &= "; number=" & mysqlError.Number.ToString(CultureInfo.InvariantCulture)
            If Not LogGate.ShouldLog(errorType, DateTime.UtcNow) Then Return
            KeepStoreLog.Error("banner-click", "Banner click not recorded. errorType=" & errorType & ".", Nothing, context)
        Catch
        End Try
    End Sub
End Class
