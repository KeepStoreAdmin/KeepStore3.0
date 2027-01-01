Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Threading
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-DB-DOWN-503-1A: a database irraggiungibile ogni pagina risponde 503 con Retry-After e un invito a riprovare, da un punto
' comune (Global.asax), invece di 421 a pagina vuota, 404 o rinvii diversi per pagina dopo decine di secondi.
' La sonda apre una connessione propria, fuori dal pool del sito (un pool esaurito non e un database spento), al massimo ogni 5 secondi.
Public NotInheritable Class KeepStoreDatabaseAvailability
    Public Const TransientItemKey As String = "KeepStoreTransientUnavailable"
    Private Const RetryAfterSeconds As Integer = 30
    Private Const ConnectionName As String = "EntropicConnectionString"

    Private Shared ReadOnly State As New KeepStoreDatabaseAvailabilityState(TimeSpan.FromSeconds(5), TimeSpan.FromSeconds(10))
    Private Shared _lastLogTicks As Long

    Private Sub New()
    End Sub

    Public Shared Function IsDown() As Boolean
        Return State.IsDown(AddressOf NowTicks, AddressOf ProbeDatabase)
    End Function

    ' Un errore del database visto altrove: anticipa la sonda, che resta l'unica a decidere.
    Public Shared Sub ReportFailure()
        State.RequestProbe()
    End Sub

    Public Shared Function ConfirmDown() As Boolean
        State.RequestProbe()
        Return IsDown()
    End Function

    Public Shared Function HasDatabaseError(ByVal ex As Exception) As Boolean
        Dim depth As Integer = 0
        While ex IsNot Nothing AndAlso depth < 12
            If TypeOf ex Is MySqlException Then Return True
            ex = ex.InnerException
            depth += 1
        End While
        Return False
    End Function

    ' Pagine e gestori che usano il database. Fuori: file statici, robots e mappa del sito (a guasto la mappa serve la copia di prima).
    Public Shared Function IsGatedPath(ByVal absolutePath As String) As Boolean
        Dim path As String = Convert.ToString(absolutePath)
        If path.Length = 0 OrElse path.EndsWith("/", StringComparison.Ordinal) Then Return True
        Dim slash As Integer = path.LastIndexOf("/"c)
        Dim fileName As String = If(slash >= 0, path.Substring(slash + 1), path)
        If fileName.Equals("robots.aspx", StringComparison.OrdinalIgnoreCase) OrElse
           fileName.Equals("sitemap.aspx", StringComparison.OrdinalIgnoreCase) Then Return False
        Return fileName.EndsWith(".aspx", StringComparison.OrdinalIgnoreCase) OrElse
               fileName.EndsWith(".ashx", StringComparison.OrdinalIgnoreCase)
    End Function

    ' Vero se ha risposto 503: chi chiama esce subito.
    Public Shared Function TryReject(ByVal context As HttpContext) As Boolean
        If context Is Nothing OrElse context.Request Is Nothing OrElse context.Request.Url Is Nothing Then Return False
        If Not IsGatedPath(context.Request.Url.AbsolutePath) Then Return False
        If Not IsDown() Then Return False
        WriteUnavailable(context)
        Return True
    End Function

    Public Shared Function BodyKind(ByVal absolutePath As String, ByVal method As String) As String
        Dim path As String = Convert.ToString(absolutePath)
        Dim slash As Integer = path.LastIndexOf("/"c)
        Dim fileName As String = If(slash >= 0, path.Substring(slash + 1), path).ToLowerInvariant()
        If fileName.EndsWith("_async.aspx", StringComparison.Ordinal) OrElse fileName.StartsWith("search_suggest", StringComparison.Ordinal) Then Return "json"
        If fileName.EndsWith(".ashx", StringComparison.Ordinal) Then Return "text"
        If String.Equals(method, "GET", StringComparison.OrdinalIgnoreCase) OrElse String.Equals(method, "HEAD", StringComparison.OrdinalIgnoreCase) Then Return "page"
        Return "post"
    End Function

    Public Shared Function Body(ByVal kind As String) As String
        Select Case kind
            Case "json"
                Return "{""ok"":false,""code"":""service_unavailable"",""message"":""Servizio momentaneamente non disponibile. Riprova tra qualche minuto.""}"
            Case "text"
                Return "Servizio momentaneamente non disponibile. Riprova tra qualche minuto."
        End Select
        Dim lead As String = If(kind = "post",
            "<p>La richiesta <strong>non &egrave; stata eseguita</strong>. Torna indietro e riprova tra qualche minuto.</p>",
            "<p>Riprova tra qualche minuto.</p><p><a href="""">Riprova ora</a></p>")
        Return "<!doctype html><html lang=""it""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width,initial-scale=1"">" &
            "<title>Servizio momentaneamente non disponibile</title>" &
            "<style>body{font-family:system-ui,Arial,sans-serif;margin:0;padding:15vh 24px;text-align:center;color:#222;background:#fff}h1{font-size:1.5rem}" &
            "a{display:inline-block;margin:8px;padding:14px 22px;border:1px solid #222;border-radius:6px;color:#222;text-decoration:none}</style></head>" &
            "<body><main><h1>Servizio momentaneamente non disponibile</h1>" & lead &
            "<p>Se stavi pagando un ordine, non pagare di nuovo: controlla prima i tuoi ordini quando il sito torna disponibile.</p></main></body></html>"
    End Function

    Public Shared Sub WriteUnavailable(ByVal context As HttpContext)
        Dim response As HttpResponse = context.Response
        Dim kind As String = BodyKind(context.Request.Url.AbsolutePath, context.Request.HttpMethod)
        ' Global.asax non aggiunge noindex alle risposte con questo segno: il motore di ricerca deve ripassare.
        context.Items(TransientItemKey) = True
        response.Clear()
        response.RedirectLocation = Nothing
        response.StatusCode = 503
        response.StatusDescription = "Service Unavailable"
        response.TrySkipIisCustomErrors = True
        response.SuppressFormsAuthenticationRedirect = True
        response.ContentType = If(kind = "json", "application/json", If(kind = "text", "text/plain", "text/html"))
        response.ContentEncoding = System.Text.Encoding.UTF8
        response.Cache.SetCacheability(HttpCacheability.NoCache)
        response.Cache.SetNoStore()
        response.AppendHeader("Retry-After", RetryAfterSeconds.ToString(System.Globalization.CultureInfo.InvariantCulture))
        response.AppendHeader("X-KeepStore-Load", "database-unavailable")
        If Not String.Equals(context.Request.HttpMethod, "HEAD", StringComparison.OrdinalIgnoreCase) Then response.Write(Body(kind))
        context.ApplicationInstance.CompleteRequest()
        LogOncePerMinute(context)
    End Sub

    Private Shared Sub LogOncePerMinute(ByVal context As HttpContext)
        Try
            Dim now As Long = NowTicks()
            Dim last As Long = Interlocked.Read(_lastLogTicks)
            If now - last < TimeSpan.TicksPerMinute Then Return
            If Interlocked.CompareExchange(_lastLogTicks, now, last) <> last Then Return
            KeepStoreLog.Error("database", "Database non raggiungibile: richieste respinte con 503", Nothing, context)
        Catch
        End Try
    End Sub

    Private Shared Function NowTicks() As Long
        Return DateTime.UtcNow.Ticks
    End Function

    ' Vero = il server risponde. Connessione propria, senza pool, 2 secondi. Un server vivo ma pieno (troppe connessioni) non e un guasto.
    Private Shared Function ProbeDatabase() As Boolean
        Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings(ConnectionName)
        If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return True
        Try
            Dim builder As New MySqlConnectionStringBuilder(settings.ConnectionString)
            builder.Pooling = False
            builder.ConnectionTimeout = 2UI
            Using connection As New MySqlConnection(builder.ConnectionString)
                connection.Open()
            End Using
            Return True
        Catch ex As MySqlException
            Return ex.Number = 1040 OrElse ex.Number = 1203 OrElse ex.Number = 1226
        Catch
            Return False
        End Try
    End Function
End Class
