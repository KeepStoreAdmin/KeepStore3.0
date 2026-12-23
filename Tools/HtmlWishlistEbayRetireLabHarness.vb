Option Strict On
Option Explicit On

Imports System
Imports System.Data
Imports MySql.Data.MySqlClient

' KS SITE-HTML-WISHLIST-EBAY-RETIRE-1A: prova del vero App_Code\KeepStoreStaySignedIn.vb (LoadSessionProfile) contro il database
' LAB LOCALE (127.0.0.1:13317), in sola lettura. Confronta ogni campo del profilo con una lettura diretta della stessa riga di vlogin:
' dopo aver tolto una colonna dalla SELECT, la data della password e CanOrder devono restare al posto giusto.
' La password arriva SOLO dalla variabile di ambiente del processo figlio (KS_LAB_PWD): mai in argv o output. Nessun dato personale
' in output (solo l'esito dei confronti). Mai su produzione. Compilato e lanciato da Tools\Test-HtmlWishlistEbayRetire.ps1 -Lab.

Public Module HtmlWishlistEbayRetireLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private _total As Integer
    Private _failed As Integer

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        _total += 1
        If ok Then
            Console.WriteLine("OK   " & name)
        Else
            _failed += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Same(ByVal a As Object, ByVal b As Object) As Boolean
        If a Is Nothing OrElse IsDBNull(a) Then Return b Is Nothing OrElse IsDBNull(b)
        If b Is Nothing OrElse IsDBNull(b) Then Return False
        Return a.GetType() Is b.GetType() AndAlso a.Equals(b)
    End Function

    Public Function Main() As Integer
        Try
            Dim user As String = Environment.GetEnvironmentVariable("KS_LAB_USER")
            Dim secret As String = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            If String.IsNullOrEmpty(user) OrElse String.IsNullOrEmpty(secret) Then
                Console.WriteLine("MISSING_ENVIRONMENT (KS_LAB_USER, KS_LAB_PWD)")
                Return 2
            End If
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1"
            csb.Port = 13317UI
            csb.Database = LabSchema
            csb.UserID = user
            ' Il segreto entra nel builder solo a runtime, dall'ambiente del processo figlio; nessun valore e scritto nel file.
            csb("Password") = secret
            ' Come Tools\CartTotalsLabHarness.vb: trasporto cifrato TLS 1.2 sul loopback locale (il LAB lo impone).
            csb.SslMode = MySqlSslMode.Required
            csb.TlsVersion = "Tls12"
            csb.ConnectionTimeout = 8UI
            csb.DefaultCommandTimeout = 30UI
            Dim cs As String = csb.ConnectionString

            Dim loginId As Integer = 0, companyId As Integer = 0, userId As Integer = 0
            Dim direct(5) As Object
            Using connection As New MySqlConnection(cs)
                connection.Open()
                Using guard As New MySqlCommand("SELECT CONCAT(@@server_uuid,'|',DATABASE())", connection)
                    If Convert.ToString(guard.ExecuteScalar()) <> LabUuid & "|" & LabSchema Then
                        Console.WriteLine("NOT_LAB")
                        Return 2
                    End If
                End Using
                Using tx As New MySqlCommand("SET SESSION TRANSACTION READ ONLY", connection)
                    tx.ExecuteNonQuery()
                End Using
                Const pick As String = "SELECT id, AziendeId, UtentiId FROM vlogin WHERE Abilitato=1 AND UtentiAbilitato=1 AND DataPassword IS NOT NULL " &
                                       "AND CanOrder IS NOT NULL AND id>0 AND AziendeId>0 AND UtentiId>0 GROUP BY id, AziendeId, UtentiId HAVING COUNT(*)=1 ORDER BY id LIMIT 1"
                Using command As New MySqlCommand(pick, connection)
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        If reader.Read() Then
                            loginId = Convert.ToInt32(reader(0))
                            companyId = Convert.ToInt32(reader(1))
                            userId = Convert.ToInt32(reader(2))
                        End If
                    End Using
                End Using
                Check(loginId > 0, "H01 riga di prova trovata nel LAB")
                If loginId <= 0 Then
                    Console.WriteLine("HWR_HARNESS_CHECKS=" & _total & " FAIL=" & _failed)
                    Return 1
                End If
                Const directSql As String = "SELECT email, CognomeNome, UltimoAccesso, COALESCE(AbilitaListino,0), DataPassword, CanOrder FROM vlogin " &
                                            "WHERE id=?l AND AziendeId=?a AND UtentiId=?u LIMIT 1"
                Using command As New MySqlCommand(directSql, connection)
                    command.Parameters.Add("?l", MySqlDbType.Int32).Value = loginId
                    command.Parameters.Add("?a", MySqlDbType.Int32).Value = companyId
                    command.Parameters.Add("?u", MySqlDbType.Int32).Value = userId
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        reader.Read()
                        For i As Integer = 0 To 5
                            direct(i) = reader(i)
                        Next
                    End Using
                End Using
            End Using

            Dim profile As StaySignedInProfile = KeepStoreStaySignedIn.LoadSessionProfile(cs, loginId, companyId, userId)
            Check(profile IsNot Nothing, "H02 il profilo si carica (la SELECT del modulo e valida su vlogin)")
            If profile IsNot Nothing Then
                Check(Same(profile.Email, direct(0)), "H03 e-mail")
                Check(Same(profile.DisplayName, direct(1)), "H04 nome")
                Check(Same(profile.LastAccess, direct(2)), "H05 ultimo accesso")
                Check(profile.PriceListEnabled = Convert.ToInt32(direct(3)), "H06 listino abilitato")
                Check(TypeOf profile.PasswordDate Is DateTime AndAlso Same(profile.PasswordDate, direct(4)), "H07 data della password al posto giusto")
                Check(Not TypeOf profile.CanOrder Is DateTime AndAlso Same(profile.CanOrder, direct(5)), "H08 CanOrder al posto giusto")
            End If
            Check(KeepStoreStaySignedIn.LoadSessionProfile(cs, loginId, companyId + 100000, userId) Is Nothing, "H09 altra azienda: nessun profilo")
            Check(KeepStoreStaySignedIn.LoadSessionProfile(cs, loginId, companyId, userId + 100000000) Is Nothing, "H10 altro utente: nessun profilo")
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name)
            _failed += 1
        End Try
        Console.WriteLine("HWR_HARNESS_CHECKS=" & _total & " FAIL=" & _failed)
        Return If(_failed = 0, 0, 1)
    End Function
End Module
