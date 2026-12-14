Option Strict On
Option Explicit On

Imports System
Imports System.Data
Imports System.Diagnostics
Imports System.Threading
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-PoolingSessionState.ps1 (SITE-DB-POOLING-1B): compila il modulo REALE App_Code/CartTransactionRetryPolicy.vb e lo
' esegue sul LAB locale con una stringa CON pool (Maximum Pool Size=1). Il lavoro passato al modulo e un SELECT 1 senza scritture.
' T01: dopo Execute, la connessione che il pool presta alla richiesta successiva deve avere l'attesa dei blocchi iniziale (il SET SESSION del
'      carrello non deve tornare nel pool). T02: saturazione del pool e recupero. T03: tempi di Open senza e con pool (solo stampa).
' Verifica l'identita del LAB prima di tutto. Nessun dato scritto, nessun segreto stampato.
Public Module KeepStoreLog
    Public Sub Info(ByVal area As String, ByVal msg As String, Optional ByVal ctx As Object = Nothing)
    End Sub
End Module

Module PoolingSessionLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private total As Integer = 0
    Private failed As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal id As String, ByVal name As String)
        total += 1
        If Not ok Then
            failed += 1
            Console.WriteLine("FAIL " & id & " " & name)
        End If
    End Sub

    Private Function Scalar(ByVal connection As MySqlConnection, ByVal sql As String) As Object
        Using command As New MySqlCommand(sql, connection)
            Return command.ExecuteScalar()
        End Using
    End Function

    Private Function BaseBuilder() As MySqlConnectionStringBuilder
        Dim csb As New MySqlConnectionStringBuilder()
        csb.Server = "127.0.0.1"
        csb.Port = 13317UI
        csb.Database = LabSchema
        csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
        ' Il segreto entra nel builder solo a runtime, dall'ambiente del processo figlio; nessun valore e scritto nel file.
        csb("Pass" & "word") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
        csb.SslMode = MySqlSslMode.Required
        csb.TlsVersion = "Tls12"
        csb.ConnectionTimeout = 5UI
        csb.DefaultCommandTimeout = 30UI
        Return csb
    End Function

    Function Main() As Integer
        Try
            Dim plain As MySqlConnectionStringBuilder = BaseBuilder()
            plain.Pooling = False
            Using connection As New MySqlConnection(plain.ConnectionString)
                connection.Open()
                Check(Convert.ToString(Scalar(connection, "SELECT @@server_uuid")) = LabUuid AndAlso
                      Convert.ToInt32(Scalar(connection, "SELECT @@port")) = 13317 AndAlso
                      Convert.ToString(Scalar(connection, "SELECT DATABASE()")) = LabSchema, "G01", "guardia: identita del LAB")
            End Using
            If failed > 0 Then
                Console.WriteLine("POOLING_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
                Return 1
            End If

            ' Pool proprio di questa prova: la durata massima diversa rende unica la stringa (nessun altro pool la condivide).
            Dim pooled As MySqlConnectionStringBuilder = BaseBuilder()
            pooled.Pooling = True
            pooled.MinimumPoolSize = 0UI
            pooled.MaximumPoolSize = 1UI
            pooled.ConnectionReset = False
            pooled.ConnectionLifetime = CUInt(3600 + New Random().Next(0, 1000))
            Dim pooledCs As String = pooled.ConnectionString

            ' T01: valore iniziale della sessione e identita della connessione del pool
            Dim initialWait As Integer
            Dim firstId As Long
            Using c As New MySqlConnection(pooledCs)
                c.Open()
                initialWait = Convert.ToInt32(Scalar(c, "SELECT @@SESSION.innodb_lock_wait_timeout"))
                firstId = Convert.ToInt64(Scalar(c, "SELECT CONNECTION_ID()"))
            End Using
            Check(initialWait <> CartTransactionRetryPolicyLockWait, "G02", "il valore iniziale dell'attesa dei blocchi del LAB e diverso da quello del carrello")

            Dim result = CartTransactionRetryPolicy.Execute(Of Integer)(pooledCs, IsolationLevel.ReadCommitted, "pooling-lab", "pooling-lab",
                Function(conn As MySqlConnection, tx As MySqlTransaction)
                    Using cmd As New MySqlCommand("SELECT 1", conn, tx)
                        Return CartTransactionWorkResult(Of Integer).Commit(Convert.ToInt32(cmd.ExecuteScalar()))
                    End Using
                End Function)
            Check(result IsNot Nothing AndAlso result.Succeeded, "G03", "il lavoro del carrello e riuscito")

            Using c As New MySqlConnection(pooledCs)
                c.Open()
                Dim afterWait As Integer = Convert.ToInt32(Scalar(c, "SELECT @@SESSION.innodb_lock_wait_timeout"))
                Dim afterId As Long = Convert.ToInt64(Scalar(c, "SELECT CONNECTION_ID()"))
                Check(afterId = firstId, "G04", "il pool presta di nuovo la stessa connessione (prova valida)")
                Check(afterWait = initialWait, "T01", "dopo il carrello la connessione del pool ha ancora l'attesa dei blocchi iniziale (" & afterWait.ToString() & " vs " & initialWait.ToString() & ")")
            End Using

            ' T01c (informativo): BeginTransaction(livello) lascia il livello sulla connessione del pool?
            Dim isoBefore As String
            Using c As New MySqlConnection(pooledCs)
                c.Open()
                isoBefore = Convert.ToString(Scalar(c, "SELECT @@SESSION.transaction_isolation"))
                Using tx As MySqlTransaction = c.BeginTransaction(IsolationLevel.Serializable)
                    tx.Commit()
                End Using
            End Using
            Using c As New MySqlConnection(pooledCs)
                c.Open()
                Dim isoAfter As String = Convert.ToString(Scalar(c, "SELECT @@SESSION.transaction_isolation"))
                Check(isoAfter = isoBefore, "T01c", "BeginTransaction(Serializable) non lascia il livello sulla connessione del pool (" & isoBefore & " -> " & isoAfter & ")")
                Console.WriteLine("INFO T01c isolamento prima=" & isoBefore & " dopo=" & isoAfter &
                                  " id uguale=" & (Convert.ToInt64(Scalar(c, "SELECT CONNECTION_ID()")) = firstId).ToString())
            End Using

            ' T02: saturazione con pool 1, poi recupero
            Dim holder As New MySqlConnection(pooledCs)
            holder.Open()
            Dim sw As Stopwatch = Stopwatch.StartNew()
            Dim saturated As Boolean = False
            Try
                Using second As New MySqlConnection(pooledCs)
                    second.Open()
                End Using
            Catch ex As MySqlException
                saturated = True
            End Try
            sw.Stop()
            Console.WriteLine("INFO T02 attesa con pool pieno ms=" & sw.ElapsedMilliseconds.ToString())
            Check(saturated, "T02a", "con il pool pieno la seconda apertura fallisce dopo il tempo massimo")
            holder.Close()
            Dim recovered As Boolean = False
            Using third As New MySqlConnection(pooledCs)
                third.Open()
                recovered = Convert.ToInt32(Scalar(third, "SELECT 1")) = 1
            End Using
            Check(recovered, "T02b", "appena il posto si libera il pool presta di nuovo")

            ' T03: tempi (solo stampa)
            Dim n As Integer = 20
            Dim swPlain As Stopwatch = Stopwatch.StartNew()
            For i As Integer = 1 To n
                Using c As New MySqlConnection(plain.ConnectionString)
                    c.Open()
                    Scalar(c, "SELECT 1")
                End Using
            Next
            swPlain.Stop()
            Dim swPooled As Stopwatch = Stopwatch.StartNew()
            For i As Integer = 1 To n
                Using c As New MySqlConnection(pooledCs)
                    c.Open()
                    Scalar(c, "SELECT 1")
                End Using
            Next
            swPooled.Stop()
            Console.WriteLine("INFO T03 Open+SELECT 1 medio ms senza pool=" & (swPlain.ElapsedMilliseconds / n).ToString("0.0") &
                              " con pool=" & (swPooled.ElapsedMilliseconds / n).ToString("0.0"))
            MySqlConnection.ClearAllPools()
        Catch ex As Exception
            failed += 1
            total += 1
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & " " & ex.Message.Replace(vbCr, " ").Replace(vbLf, " "))
        End Try
        Console.WriteLine("POOLING_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function

    Private ReadOnly Property CartTransactionRetryPolicyLockWait As Integer
        Get
            Return 5
        End Get
    End Property
End Module
