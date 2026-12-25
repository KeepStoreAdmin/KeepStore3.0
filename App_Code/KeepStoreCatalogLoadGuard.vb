Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Threading
Imports System.Web

' CATALOG-LOAD-GUARD-1A. Tetto alle pagine di articoli.aspx elaborate insieme: un'ondata di robot sul catalogo non deve
' togliere il server a HOME, scheda, carrello e ordini. Oltre il tetto: 503 leggero, senza sessione ne database, che riprova da solo.
' Meta dei posti resta a chi ha gia una sessione del sito; una sola sessione non supera la meta (le sue richieste si aspettano a vicenda).
' Contatori per applicazione. Un difetto della protezione lascia passare la richiesta.
' Chiavi facoltative in appSettings: KeepStoreCatalogLoadGuardEnabled ("false" spegne), KeepStoreCatalogLoadMax (2-200).
Public NotInheritable Class KeepStoreCatalogLoadGuard
    Private Const TicketKey As String = "KeepStore.CatalogLoad.Ticket"
    Private Const RejectedKey As String = "KeepStore.CatalogLoad.Rejected"
    Private Const MinimumMax As Integer = 6
    Private Const MaxSessionLength As Integer = 128

    Private Shared ReadOnly _enabled As Boolean = Not String.Equals(ReadSetting("KeepStoreCatalogLoadGuardEnabled"), "false", StringComparison.OrdinalIgnoreCase)
    Private Shared ReadOnly _gate As New KeepStoreCatalogLoadGate(ResolveMax(ReadSetting("KeepStoreCatalogLoadMax"), Environment.ProcessorCount))
    Private Shared _rejected As Long
    Private Shared _reported As Long
    Private Shared _lastLogTicks As Long

    Private Sub New()
    End Sub

    Public Shared Sub Enter(ByVal context As HttpContext)
        Try
            If Not _enabled OrElse context Is Nothing Then Return
            If Not String.Equals(context.Request.AppRelativeCurrentExecutionFilePath, "~/articoli.aspx", StringComparison.OrdinalIgnoreCase) Then Return
            Dim session As String = ReadCookie(context.Request.Headers("Cookie"), KeepStoreStaySignedInWeb.SessionCookieName())
            If Not MustCount(context.Request.HttpMethod, session) Then Return

            Dim ticket As IDisposable = _gate.TryEnter(session)
            If ticket Is Nothing Then
                Reject(context)
                Return
            End If
            Try
                context.Items(TicketKey) = ticket
                context.DisposeOnPipelineCompleted(ticket)
            Catch
                ticket.Dispose()
            End Try
        Catch
        End Try
    End Sub

    Public Shared Sub Leave(ByVal context As HttpContext)
        Try
            Dim ticket As IDisposable = TryCast(context.Items(TicketKey), IDisposable)
            If ticket IsNot Nothing Then ticket.Dispose()
        Catch
        End Try
    End Sub

    Public Shared Function IsRejected(ByVal context As HttpContext) As Boolean
        Return context IsNot Nothing AndAlso context.Items(RejectedKey) IsNot Nothing
    End Function

    ' Un postback vero arriva sempre da una pagina gia aperta, quindi con la sessione: passa senza contare.
    Public Shared Function MustCount(ByVal method As String, ByVal session As String) As Boolean
        Return Not (String.Equals(method, "POST", StringComparison.OrdinalIgnoreCase) AndAlso session.Length > 0)
    End Function

    Public Shared Function ResolveMax(ByVal configured As String, ByVal processors As Integer) As Integer
        Dim value As Integer
        If Integer.TryParse(configured, NumberStyles.None, CultureInfo.InvariantCulture, value) AndAlso value >= 2 AndAlso value <= 200 Then Return value
        Return Math.Max(MinimumMax, processors)
    End Function

    Public Shared Function ReadCookie(ByVal header As String, ByVal name As String) As String
        If String.IsNullOrEmpty(header) Then Return String.Empty
        For Each part As String In header.Split(";"c)
            Dim item As String = part.Trim()
            If Not item.StartsWith(name & "=", StringComparison.Ordinal) Then Continue For
            Dim value As String = item.Substring(name.Length + 1).Trim()
            If value.Length > 0 AndAlso value.Length <= MaxSessionLength Then Return value
        Next
        Return String.Empty
    End Function

    Public Shared Function BusyPage(ByVal homeUrl As String, ByVal seconds As Integer) As String
        Return "<!doctype html><html lang=""it""><head><meta charset=""utf-8""><meta name=""viewport"" content=""width=device-width,initial-scale=1"">" &
            "<meta http-equiv=""refresh"" content=""" & seconds.ToString(CultureInfo.InvariantCulture) & """><title>Catalogo molto richiesto</title>" &
            "<style>body{font-family:system-ui,Arial,sans-serif;margin:0;padding:15vh 24px;text-align:center;color:#222;background:#fff}h1{font-size:1.5rem}" &
            "a{display:inline-block;margin:8px;padding:14px 22px;border:1px solid #222;border-radius:6px;color:#222;text-decoration:none}</style></head>" &
            "<body><main><h1>Il catalogo &egrave; molto richiesto in questo momento</h1><p>La pagina riprova da sola tra pochi secondi.</p>" &
            "<p><a href="""">Riprova ora</a><a href=""" & HttpUtility.HtmlAttributeEncode(homeUrl) & """>Vai alla home</a></p></main></body></html>"
    End Function

    Private Shared Sub Reject(ByVal context As HttpContext)
        Dim count As Long = Interlocked.Increment(_rejected)
        ' Attese diverse fra loro, per non far tornare tutti nello stesso istante.
        Dim seconds As Integer = 4 + CInt(count Mod 5)
        Dim body As String = BusyPage(VirtualPathUtility.ToAbsolute("~/Default.aspx"), seconds)
        Dim response As HttpResponse = context.Response
        context.Items(RejectedKey) = True
        response.Clear()
        response.StatusCode = 503
        response.StatusDescription = "Service Unavailable"
        response.TrySkipIisCustomErrors = True
        response.ContentType = "text/html"
        response.Cache.SetCacheability(HttpCacheability.NoCache)
        response.Cache.SetNoStore()
        response.AppendHeader("Retry-After", seconds.ToString(CultureInfo.InvariantCulture))
        response.AppendHeader("X-KeepStore-Load", "catalog-busy")
        If Not String.Equals(context.Request.HttpMethod, "HEAD", StringComparison.OrdinalIgnoreCase) Then response.Write(body)
        context.ApplicationInstance.CompleteRequest()
        Report(count)
    End Sub

    ' Al massimo una riga al minuto, solo quando ci sono rifiuti.
    Private Shared Sub Report(ByVal count As Long)
        Dim nowTicks As Long = DateTime.UtcNow.Ticks
        Dim lastTicks As Long = Interlocked.Read(_lastLogTicks)
        If nowTicks - lastTicks < TimeSpan.TicksPerMinute Then Return
        If Interlocked.CompareExchange(_lastLogTicks, nowTicks, lastTicks) <> lastTicks Then Return
        Dim since As Long = count - Interlocked.Exchange(_reported, count)
        KeepStoreLog.Info("catalog-load", "Catalogo occupato: " & since.ToString(CultureInfo.InvariantCulture) & " richieste rimandate dall'ultima riga, posti in uso " &
            _gate.Active.ToString(CultureInfo.InvariantCulture) & " di " & _gate.Max.ToString(CultureInfo.InvariantCulture) & ".")
    End Sub

    Private Shared Function ReadSetting(ByVal name As String) As String
        Try
            Return If(ConfigurationManager.AppSettings(name), String.Empty).Trim()
        Catch
            Return String.Empty
        End Try
    End Function
End Class

Public NotInheritable Class KeepStoreCatalogLoadGate
    Private ReadOnly _sync As New Object()
    Private ReadOnly _sessions As New Dictionary(Of String, Integer)(StringComparer.Ordinal)
    Private ReadOnly _max As Integer
    Private ReadOnly _half As Integer
    Private _total As Integer
    Private _anonymous As Integer

    Public Sub New(ByVal max As Integer)
        _max = Math.Max(2, max)
        _half = _max \ 2
    End Sub

    Public ReadOnly Property Max As Integer
        Get
            Return _max
        End Get
    End Property

    Public ReadOnly Property Active As Integer
        Get
            SyncLock _sync
                Return _total
            End SyncLock
        End Get
    End Property

    Public ReadOnly Property ActiveSessions As Integer
        Get
            SyncLock _sync
                Return _sessions.Count
            End SyncLock
        End Get
    End Property

    ' Il posto da liberare, oppure Nothing se non c'e posto.
    Public Function TryEnter(ByVal session As String) As IDisposable
        Dim key As String = If(session, String.Empty)
        Dim ticket As New Ticket(Me, key)
        SyncLock _sync
            If _total >= _max Then Return Nothing
            If key.Length = 0 Then
                If _anonymous >= _half Then Return Nothing
                _anonymous += 1
            Else
                Dim held As Integer = 0
                _sessions.TryGetValue(key, held)
                If held >= _half Then Return Nothing
                _sessions(key) = held + 1
            End If
            _total += 1
        End SyncLock
        Return ticket
    End Function

    Private Sub Release(ByVal key As String)
        SyncLock _sync
            _total -= 1
            If key.Length = 0 Then
                _anonymous -= 1
            ElseIf _sessions(key) <= 1 Then
                _sessions.Remove(key)
            Else
                _sessions(key) -= 1
            End If
        End SyncLock
    End Sub

    Private NotInheritable Class Ticket
        Implements IDisposable
        Private ReadOnly _gate As KeepStoreCatalogLoadGate
        Private ReadOnly _key As String
        Private _released As Integer

        Public Sub New(ByVal gate As KeepStoreCatalogLoadGate, ByVal key As String)
            _gate = gate
            _key = key
        End Sub

        Public Sub Dispose() Implements IDisposable.Dispose
            If Interlocked.Exchange(_released, 1) <> 0 Then Return
            _gate.Release(_key)
        End Sub
    End Class
End Class
