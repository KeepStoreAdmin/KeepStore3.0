Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.Threading
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-ACCESS-HISTORY-1A: storico di iscrizioni, accessi e ordini con indirizzo IP e porta di origine, nella tabella `log`.
' Regole: si scrive solo a operazione riuscita; un errore qui non arriva mai a chi chiama; senza le colonne nuove non si scrive niente e tutto resta come prima.
' Le righe durano RetentionMonths mesi (scritto nella pagina Privacy): le vecchie si cancellano da sole, a piccoli gruppi, mai durante un ordine.
' Mai l'indirizzo IP nei file di registro.
Public NotInheritable Class KeepStoreAccessHistory
    Public Const EventRegistration As String = "Iscrizione"
    Public Const EventSignIn As String = "Accesso"
    Public Const EventDevice As String = "Accesso automatico"
    Public Const EventOrder As String = "Ordine"
    Public Const EventQuote As String = "Preventivo"
    ' Carta pagata prima dell'ordine: il documento lo crea la risposta della banca, quando il cliente puo non esserci piu.
    Public Const EventCardStart As String = "Pagamento con carta avviato"

    Public Const RetentionMonths As Integer = 12
    Private Const CommandSeconds As Integer = 2
    Private Const PurgeRows As Integer = 1000
    Private Const PauseMinutes As Integer = 10
    Private Const IpCapacity As Integer = 45

    Private Shared _pausedUntilTicks As Long = 0
    Private Shared _nextPurgeTicks As Long = 0

    Private Sub New()
    End Sub

    ' Con una connessione propria: accesso, iscrizione, avvio del pagamento.
    Public Shared Sub Record(ByVal context As HttpContext, ByVal eventName As String, ByVal companyId As Integer, ByVal loginId As Integer, ByVal utentiId As Integer)
        Try
            If IsPaused() Then Return
            Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
            If settings Is Nothing Then Return
            Using connection As New MySqlConnection(settings.ConnectionString)
                connection.Open()
                If RecordOn(connection, context, eventName, companyId, loginId, utentiId, 0) AndAlso eventName <> EventCardStart Then PurgeIfDue(connection)
            End Using
        Catch ex As Exception
            Report(ex, context)
        End Try
    End Sub

    ' Sulla connessione gia aperta di chi chiama e fuori da ogni transazione: ordine appena confermato.
    Public Shared Function RecordOn(ByVal connection As MySqlConnection, ByVal context As HttpContext, ByVal eventName As String, ByVal companyId As Integer,
                                    ByVal loginId As Integer, ByVal utentiId As Integer, ByVal documentId As Integer) As Boolean
        Try
            If IsPaused() OrElse context Is Nothing OrElse companyId <= 0 Then Return False
            Return Insert(connection, eventName, companyId, loginId, utentiId, documentId, context.Request.UserHostAddress, context.Request.ServerVariables("REMOTE_PORT"))
        Catch ex As Exception
            Report(ex, context)
            Return False
        End Try
    End Function

    Public Shared Function Insert(ByVal connection As MySqlConnection, ByVal eventName As String, ByVal companyId As Integer, ByVal loginId As Integer,
                                  ByVal utentiId As Integer, ByVal documentId As Integer, ByVal rawIp As String, ByVal rawPort As String) As Boolean
        Dim ip As String = KeepStoreClientIpFit.Fit(LoginAccessAuditRecorder.NormalizeClientIp(rawIp), IpCapacity)
        Using command As New MySqlCommand("INSERT INTO `log` (Ip, Porta, Evento, AziendeId, LoginId, UtentiId, DocumentiId) " &
                                          "VALUES (@Ip, @Porta, @Evento, @AziendeId, @LoginId, @UtentiId, @DocumentiId)", connection)
            command.CommandTimeout = CommandSeconds
            command.Parameters.Add("@Ip", MySqlDbType.VarChar, IpCapacity).Value = If(ip Is Nothing, CType(DBNull.Value, Object), ip)
            command.Parameters.Add("@Porta", MySqlDbType.Int32).Value = OptionalNumber(ParsePort(rawPort))
            command.Parameters.Add("@Evento", MySqlDbType.VarChar, 50).Value = eventName
            command.Parameters.Add("@AziendeId", MySqlDbType.Int32).Value = companyId
            command.Parameters.Add("@LoginId", MySqlDbType.Int32).Value = OptionalNumber(loginId)
            command.Parameters.Add("@UtentiId", MySqlDbType.Int32).Value = OptionalNumber(utentiId)
            command.Parameters.Add("@DocumentiId", MySqlDbType.Int32).Value = OptionalNumber(documentId)
            Return command.ExecuteNonQuery() = 1
        End Using
    End Function

    ' 0 = porta assente o non valida.
    Public Shared Function ParsePort(ByVal raw As String) As Integer
        Dim port As Integer = 0
        If Not Integer.TryParse(raw, NumberStyles.None, CultureInfo.InvariantCulture, port) OrElse port > 65535 Then Return 0
        Return port
    End Function

    Private Shared Function OptionalNumber(ByVal value As Integer) As Object
        Return If(value > 0, CType(value, Object), DBNull.Value)
    End Function

    ' Accesso della registrazione appena scritta, letto nella sua stessa transazione: una riga sola, altrimenti 0. Un errore non annulla la registrazione.
    Public Shared Function NewLoginId(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal utentiId As Integer) As Integer
        Try
            Dim found As Integer = 0
            Dim rows As Integer = 0
            Using command As New MySqlCommand("SELECT id FROM login WHERE UtentiId = @UtentiId LIMIT 2", connection, transaction)
                command.Parameters.Add("@UtentiId", MySqlDbType.Int32).Value = utentiId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        rows += 1
                        found = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture)
                    End While
                End Using
            End Using
            Return If(rows = 1, found, 0)
        Catch
            Return 0
        End Try
    End Function

    Private Shared Sub PurgeIfDue(ByVal connection As MySqlConnection)
        Dim due As Long = Interlocked.Read(_nextPurgeTicks)
        Dim now As DateTime = DateTime.UtcNow
        If now.Ticks < due Then Return
        If Interlocked.CompareExchange(_nextPurgeTicks, now.AddHours(1).Ticks, due) <> due Then Return
        ' Gruppo pieno: c'e altro da cancellare, si riprende fra un minuto invece che fra un'ora.
        If Purge(connection) >= PurgeRows Then Interlocked.Exchange(_nextPurgeTicks, now.AddMinutes(1).Ticks)
    End Sub

    ' Solo le righe scritte da questa classe e piu vecchie della durata dichiarata.
    Public Shared Function Purge(ByVal connection As MySqlConnection) As Integer
        Using command As New MySqlCommand("DELETE FROM `log` WHERE Evento IN (@e1, @e2, @e3, @e4, @e5, @e6) AND DataOra < NOW() - INTERVAL " &
                                          RetentionMonths.ToString(CultureInfo.InvariantCulture) & " MONTH ORDER BY DataOra, ID LIMIT " &
                                          PurgeRows.ToString(CultureInfo.InvariantCulture), connection)
            command.CommandTimeout = CommandSeconds
            command.Parameters.AddWithValue("@e1", EventRegistration)
            command.Parameters.AddWithValue("@e2", EventSignIn)
            command.Parameters.AddWithValue("@e3", EventDevice)
            command.Parameters.AddWithValue("@e4", EventOrder)
            command.Parameters.AddWithValue("@e5", EventQuote)
            command.Parameters.AddWithValue("@e6", EventCardStart)
            Return command.ExecuteNonQuery()
        End Using
    End Function

    Public Shared Function IsPaused() As Boolean
        Return DateTime.UtcNow.Ticks < Interlocked.Read(_pausedUntilTicks)
    End Function

    ' Colonne o tabella assenti, o permesso mancante: archivio non ancora pronto, si riprova piu tardi senza riempire il registro.
    Private Shared Sub Report(ByVal ex As Exception, ByVal context As HttpContext)
        Try
            Dim mysqlError As MySqlException = TryCast(ex, MySqlException)
            Dim number As Integer = If(mysqlError Is Nothing, 0, mysqlError.Number)
            If number = 1054 OrElse number = 1146 OrElse number = 1142 Then Interlocked.Exchange(_pausedUntilTicks, DateTime.UtcNow.AddMinutes(PauseMinutes).Ticks)
            KeepStoreLog.Error("access-history", "Access history not recorded. Error type: " & ex.GetType().Name & " " & number.ToString(CultureInfo.InvariantCulture) & ".", Nothing, context)
        Catch
        End Try
    End Sub
End Class
