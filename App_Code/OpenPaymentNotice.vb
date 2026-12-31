Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-PAYPAL-FINISH-1A: il cliente che ha gia un pagamento aperto da poco (carta o PayPal, prima dell'ordine) viene avvisato prima di aprirne un altro.
' Si avvisa una volta per ogni pagamento aperto; se il cliente conferma di nuovo si prosegue. Un errore di lettura non ferma mai il checkout.
Public NotInheritable Class OpenPaymentNotice
    Private Sub New()
    End Sub

    Public Const RecentMinutes As Integer = 20
    Private Const SessionPrefix As String = "KeepStore:OpenPayment:"
    Public Const Message As String = "Hai già un pagamento aperto, forse in un'altra scheda. Se lo hai completato non pagare di nuovo: controlla prima i tuoi ordini. Se invece non hai pagato, conferma di nuovo l'ordine da qui."

    Public Shared Function PayPalKey(ByVal attemptId As Long) As String
        Return "P" & attemptId.ToString(CultureInfo.InvariantCulture)
    End Function

    ' Pagamenti aperti dello stesso cliente e della stessa azienda, per un'altra conferma del carrello. Con un ordine gia legato non sono piu aperti.
    Public Shared Function FindOpen(ByVal connectionString As String, ByVal companyId As Integer, ByVal loginId As Long, ByVal requestId As String) As List(Of String)
        Dim open As New List(Of String)()
        If companyId <= 0 OrElse loginId <= 0 Then Return open
        Read(open, "C", connectionString, companyId, loginId, requestId,
             "SELECT Id FROM bancasella_checkout_tentativi WHERE LoginId=?login AND AziendeId=?azienda AND Stato IN ('AVVIATO','PAGATO') AND RequestId<>?richiesta " &
             "AND DataAvvio >= NOW() - INTERVAL ?minuti MINUTE")
        Read(open, "P", connectionString, companyId, loginId, requestId,
             "SELECT Id FROM paypal_checkout_tentativi WHERE LoginId=?login AND AziendeId=?azienda AND CurrentSlot=1 AND DocumentiId IS NULL AND Stato IN ('CREATED','AUTHORIZED') " &
             "AND DraftRequestId<>?richiesta AND UpdatedAt >= NOW() - INTERVAL ?minuti MINUTE")
        Return open
    End Function

    Private Shared Sub Read(ByVal open As List(Of String), ByVal prefix As String, ByVal connectionString As String, ByVal companyId As Integer,
                            ByVal loginId As Long, ByVal requestId As String, ByVal sql As String)
        Try
            Using connection As New MySqlConnection(connectionString)
                connection.Open()
                Using command As New MySqlCommand(sql, connection)
                    command.Parameters.Add("?login", MySqlDbType.Int64).Value = loginId
                    command.Parameters.Add("?azienda", MySqlDbType.Int32).Value = companyId
                    command.Parameters.Add("?richiesta", MySqlDbType.VarChar, 32).Value = Convert.ToString(requestId)
                    command.Parameters.Add("?minuti", MySqlDbType.Int32).Value = RecentMinutes
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            open.Add(prefix & Convert.ToString(reader(0), CultureInfo.InvariantCulture))
                        End While
                    End Using
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1146
            ' Metodo di pagamento non installato su questo database.
        Catch ex As Exception
            KeepStoreLog.Error("checkout", "Pagamenti aperti non leggibili: " & ex.GetType().Name, Nothing, HttpContext.Current)
        End Try
    End Sub

    ' True = da avvisare adesso; da qui in poi quei pagamenti sono noti al cliente.
    Public Shared Function ShouldWarn(ByVal session As HttpSessionStateBase, ByVal open As List(Of String)) As Boolean
        If session Is Nothing OrElse open Is Nothing Then Return False
        Dim warn As Boolean = False
        For Each key As String In open
            If session(SessionPrefix & key) Is Nothing Then warn = True
            Acknowledge(session, key)
        Next
        Return warn
    End Function

    Public Shared Sub Acknowledge(ByVal session As HttpSessionStateBase, ByVal key As String)
        If session IsNot Nothing Then session(SessionPrefix & key) = 1
    End Sub
End Class
