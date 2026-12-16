Option Strict On
Option Explicit On

Imports System
Imports System.Globalization
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-BancaSellaEmailAfterPayment.ps1, parte LAB: esegue la lettura PRODUTTIVA KeepStoreCardOrderEmailPolicy.LoadDue sullo schema
' reale del LAB. Prepara un ordine di prova dentro una transazione (ordine web, pagato, metodo carta con il campo a 0, riga del checkout), cambia una
' condizione per volta e alla fine ANNULLA tutto. Utente e segreto arrivano dall'ambiente del processo e non vengono mai stampati.
Module BancaSellaEmailAfterPaymentLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private total As Integer = 0
    Private failed As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        total += 1
        If Not ok Then
            failed += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Scalar(ByVal connection As MySqlConnection, ByVal tx As MySqlTransaction, ByVal sql As String) As Object
        Using command As New MySqlCommand(sql, connection, tx)
            Return command.ExecuteScalar()
        End Using
    End Function

    Private Function LongOf(ByVal connection As MySqlConnection, ByVal tx As MySqlTransaction, ByVal sql As String) As Long
        Dim value As Object = Scalar(connection, tx, sql)
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return 0L
        Return Convert.ToInt64(value, CultureInfo.InvariantCulture)
    End Function

    Private Sub Exec(ByVal connection As MySqlConnection, ByVal tx As MySqlTransaction, ByVal sql As String)
        Using command As New MySqlCommand(sql, connection, tx)
            command.ExecuteNonQuery()
        End Using
    End Sub

    Private Function Summary() As Integer
        Console.WriteLine("EMAIL_AFTER_PAYMENT_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function

    Function Main() As Integer
        Try
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1"
            csb.Port = 13317UI
            csb.Database = LabSchema
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Password") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.SslMode = MySqlSslMode.Required
            csb.TlsVersion = "Tls12"
            csb.ConnectionTimeout = 8UI
            csb.DefaultCommandTimeout = 60UI
            Using connection As New MySqlConnection(csb.ConnectionString)
                connection.Open()
                Check(Convert.ToString(Scalar(connection, Nothing, "SELECT @@server_uuid")) = LabUuid AndAlso LongOf(connection, Nothing, "SELECT @@port") = 13317L AndAlso
                      Convert.ToString(Scalar(connection, Nothing, "SELECT DATABASE()")) = LabSchema, "guardia: identita del LAB")
                If failed > 0 Then Return Summary()

                Dim tx As MySqlTransaction = connection.BeginTransaction()
                Try
                    ' Un documento con un accesso web del suo cliente nella sua azienda, che ha anche un metodo carta.
                    Dim documentId As Long = LongOf(connection, tx,
                        "SELECT d.id FROM documenti d INNER JOIN vlogin v ON v.utentiid=d.UtentiId AND v.AziendeID=d.AziendeId " &
                        "WHERE d.TipoDocumentiId=4 AND EXISTS (SELECT 1 FROM pagamentitipo p WHERE p.AziendeID=d.AziendeId AND p.OnLine=3) " &
                        "AND NOT EXISTS (SELECT 1 FROM ordini_web_idempotenza i WHERE i.DocumentiId=d.id) ORDER BY d.id DESC LIMIT 1")
                    Check(documentId > 0, "dati del LAB: documento con accesso web e metodo carta")
                    If documentId <= 0 Then Return Summary()

                    Dim id As String = documentId.ToString(CultureInfo.InvariantCulture)
                    Dim companyId As Long = LongOf(connection, tx, "SELECT AziendeId FROM documenti WHERE id=" & id)
                    Dim userId As Long = LongOf(connection, tx, "SELECT UtentiId FROM documenti WHERE id=" & id)
                    Dim loginId As Long = LongOf(connection, tx, "SELECT MIN(id) FROM vlogin WHERE utentiid=" & userId.ToString() & " AND AziendeID=" & companyId.ToString())
                    Dim card As String = LongOf(connection, tx, "SELECT MIN(id) FROM pagamentitipo WHERE OnLine=3 AND AziendeID=" & companyId.ToString()).ToString()
                    Dim notCard As String = LongOf(connection, tx, "SELECT MIN(id) FROM pagamentitipo WHERE COALESCE(OnLine,0)<>3 AND AziendeID=" & companyId.ToString()).ToString()
                    Dim number As Long = LongOf(connection, tx, "SELECT NDocumento FROM documenti WHERE id=" & id)

                    Dim due As String = "UPDATE documenti SET OrigineOrdine='WEB', Pagato=1, PagamentiTipoId=" & card & " WHERE id=" & id
                    Exec(connection, tx, due)
                    Exec(connection, tx, "UPDATE pagamentitipo SET InviaEmailOrdinePrimaPagamento=0 WHERE id=" & card)
                    Check(KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId)) Is Nothing, "senza la riga del checkout non parte")
                    Exec(connection, tx, "INSERT INTO ordini_web_idempotenza (RequestId,LoginId,TipoDocumentiId,PayloadFingerprint,Stato,DataCreazione,DocumentiId) VALUES " &
                                         "(REPLACE(UUID(),'-',''), " & loginId.ToString() & ", 4, REPEAT('a',64), 'COMPLETED', CURRENT_TIMESTAMP(6), " & id & ")")

                    Dim facts As CardOrderEmailFacts = KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId))
                    Check(facts IsNot Nothing AndAlso facts.DocumentId = CInt(documentId) AndAlso facts.CompanyId = CInt(companyId) AndAlso facts.UtentiId = userId AndAlso
                          facts.LoginId = loginId AndAlso facts.DocumentNumber = number, "ordine web carta pagato con campo 0: conferma dovuta con i dati giusti")
                    Check(KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId) + 100000000) Is Nothing, "documento inesistente")

                    Exec(connection, tx, "UPDATE documenti SET OrigineOrdine='' WHERE id=" & id)
                    Check(KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId)) Is Nothing, "ordine non del sito: non parte")
                    Exec(connection, tx, due)
                    Exec(connection, tx, "UPDATE documenti SET Pagato=0 WHERE id=" & id)
                    Check(KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId)) Is Nothing, "non pagato: non parte")
                    Exec(connection, tx, due)
                    Exec(connection, tx, "UPDATE documenti SET PagamentiTipoId=" & notCard & " WHERE id=" & id)
                    Exec(connection, tx, "UPDATE pagamentitipo SET InviaEmailOrdinePrimaPagamento=0 WHERE id=" & notCard)
                    Check(notCard <> "0" AndAlso KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId)) Is Nothing, "metodo diverso dalla carta: non parte")
                    Exec(connection, tx, due)
                    Exec(connection, tx, "UPDATE pagamentitipo SET InviaEmailOrdinePrimaPagamento=1 WHERE id=" & card)
                    Check(KeepStoreCardOrderEmailPolicy.LoadDue(connection, tx, CInt(documentId)) Is Nothing, "campo a 1: la conferma e gia partita alla creazione")
                Finally
                    tx.Rollback()
                    tx.Dispose()
                End Try
            End Using
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & ": " & ex.Message)
            failed += 1
        End Try
        Return Summary()
    End Function
End Module
