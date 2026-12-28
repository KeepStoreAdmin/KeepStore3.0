Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Reflection
Imports System.Text.RegularExpressions
Imports System.Threading
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-TemporaryPassword.ps1 (SITE-TEMPORARY-PASSWORD-1A), parte LAB: servizi REALI KeepStoreTemporaryPassword e PasswordResetTokenService.
' Clienti e accessi sintetici cancellati alla fine; identita del LAB verificata prima di tutto; segreto dall'ambiente del processo. Solo ASCII.

Public Module KeepStoreLog
    Public ReadOnly Lines As New List(Of String)()
    Public Sub Info(ByVal area As String, ByVal msg As String, Optional ByVal ctx As System.Web.HttpContext = Nothing)
        SyncLock Lines
            Lines.Add(area & " | " & msg)
        End SyncLock
    End Sub
    Public Sub [Error](ByVal area As String, ByVal msg As String, ByVal ex As Exception, Optional ByVal ctx As System.Web.HttpContext = Nothing)
        SyncLock Lines
            Lines.Add(area & " | ERROR | " & msg & If(ex Is Nothing, "", " " & ex.GetType().Name))
        End SyncLock
    End Sub
End Module

Public NotInheritable Class KeepStoreAuthAttemptLimitWeb
    Public Shared Sub ClearLogin(ByVal context As System.Web.HttpContext, ByVal loginId As Integer)
    End Sub
End Class

' L'avviso di sicurezza si prova in Tools/Test-SignupNotices.ps1: qui non deve partire niente.
Public Class KeepStoreSecurityRecipient
End Class

Public NotInheritable Class KeepStoreAccountSecurityNotice
    Public Const PasswordChange As Integer = 1
    Public Shared Function ReadRecipient(ByVal conn As MySqlConnection, ByVal tx As MySqlTransaction, ByVal loginId As Integer) As KeepStoreSecurityRecipient
        Return Nothing
    End Function
    Public Shared Sub Send(ByVal context As System.Web.HttpContext, ByVal account As KeepStoreSecurityRecipient, ByVal change As Integer)
    End Sub
End Class

Module TemporaryPasswordLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private failed As Integer = 0
    Private total As Integer = 0
    Private cs As String = ""
    Private tag As String = ""
    Private db As MySqlConnection
    Private ReadOnly Customers As New List(Of Integer)()
    Private ReadOnly Logins As New List(Of Integer)()

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        total += 1
        If Not ok Then failed += 1
        Console.WriteLine(If(ok, "OK ", "FAIL ") & name)
    End Sub

    Private Function Scalar(ByVal sql As String) As String
        Using cmd As New MySqlCommand(sql, db)
            Return Convert.ToString(cmd.ExecuteScalar())
        End Using
    End Function

    Private Function Exec(ByVal sql As String) As Integer
        Using cmd As New MySqlCommand(sql, db)
            Return cmd.ExecuteNonQuery()
        End Using
    End Function

    Private Function Open() As MySqlConnection
        Dim connection As New MySqlConnection(cs)
        connection.Open()
        Return connection
    End Function

    Private Function NewCustomer(ByVal companyId As Integer) As Integer
        Dim n As String = tag & (Customers.Count + 1).ToString()
        Exec("INSERT INTO utenti (AziendeId, UtentiTipoId, RagioneSociale, CognomeNome, Email, Abilitato, Listino) VALUES (" & companyId & ", 1, 'KSP" & n & "', 'Prova provvisoria', 'ks.provv." & n & "@example.invalid', 1, 1)")
        Dim id As Integer = Integer.Parse(Scalar("SELECT LAST_INSERT_ID()"))
        Customers.Add(id)
        Return id
    End Function

    Private Function NewLogin(ByVal customerId As Integer, ByVal userName As String) As Integer
        Dim mail As String = "ks.provv.l" & tag & (Logins.Count + 1).ToString() & "@example.invalid"
        Exec("INSERT INTO login (UtentiId, UserName, Password, email, CognomeNome, Abilitato) VALUES (" & customerId & ", '" & userName & "', 'Vecchia-" & tag & "', '" & mail & "', 'Prova Invito', 1)")
        Dim id As Integer = Integer.Parse(Scalar("SELECT LAST_INSERT_ID()"))
        Logins.Add(id)
        Return id
    End Function

    Private Function Hash(ByVal loginId As Integer, ByVal shown As String) As String
        Return KeepStoreTemporaryPassword.CodeHash(loginId, KeepStoreTemporaryPassword.Normalize(shown))
    End Function

    ' Quello che fa il gestionale: codice non annullato, 24 ore.
    Private Function NewCode(ByVal loginId As Integer, Optional ByVal minutes As Integer = 1440) As String
        Dim text As String = ""
        Dim raw As Byte() = Guid.NewGuid().ToByteArray()
        For i As Integer = 0 To 11
            text &= KeepStoreTemporaryPassword.Alphabet(raw(i) Mod KeepStoreTemporaryPassword.Alphabet.Length)
            If i = 3 OrElse i = 7 Then text &= "-"
        Next
        Exec("INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, CreatedBy) VALUES (" & loginId & ", '" & Hash(loginId, text) & "', NOW(), DATE_ADD(NOW(), INTERVAL " & minutes & " MINUTE), 'gestionale_provvisoria')")
        Return text
    End Function

    Private Function Valid(ByVal token As String, ByVal companyId As Integer) As Boolean
        Dim info As PasswordResetTokenInfo = Nothing
        Return PasswordResetTokenService.TryValidateToken(token, info, companyId) AndAlso info.IsTemporary AndAlso Not info.IsInvite
    End Function

    Private Function Rows(ByVal loginId As Integer, ByVal where As String) As Integer
        Return Integer.Parse(Scalar("SELECT COUNT(*) FROM login_password_reset_tokens WHERE LoginId = " & loginId & " AND " & where))
    End Function

    Private Sub Refused(ByVal name As String, ByVal companyId As Integer, ByVal loginId As Integer, ByVal typed As String)
        Dim titles As Integer = Rows(loginId, "CreatedBy = 'web_provvisoria'")
        Dim outcome As String = "errore"
        Try
            outcome = KeepStoreTemporaryPassword.TryConsume(cs, companyId, loginId, typed)
        Catch ex As InvalidOperationException
        End Try
        Check(outcome = "" AndAlso Rows(loginId, "CreatedBy = 'web_provvisoria'") = titles, name)
    End Sub

    Private Sub InjectConnectionString()
        ' La stringa entra nella configurazione solo in memoria: nessun segreto in un file.
        Dim settings As ConnectionStringSettingsCollection = ConfigurationManager.ConnectionStrings
        GetType(ConfigurationElementCollection).GetField("bReadOnly", BindingFlags.Instance Or BindingFlags.NonPublic).SetValue(settings, False)
        settings.Add(New ConnectionStringSettings("EntropicConnectionString", cs))
    End Sub

    Private Sub Run()
        Dim companies As New List(Of Integer)()
        Using cmd As New MySqlCommand("SELECT Id FROM aziende ORDER BY Id LIMIT 2", db), reader As MySqlDataReader = cmd.ExecuteReader()
            While reader.Read()
                companies.Add(Convert.ToInt32(reader.GetValue(0)))
            End While
        End Using
        Dim a As Integer = companies(0)
        Dim b As Integer = companies(1)

        Check(KeepStoreTemporaryPassword.CodeHash(42, KeepStoreTemporaryPassword.Normalize(" abcd-efgh-jkmn ")) = "a268f31f68f802ec0a73ba894deb1c3ea2c6f8307c19f863ca8f37657a3dcac2", "V1 vettore comune col gestionale")
        Check(KeepStoreTemporaryPassword.Normalize("ABCD-EFGH-JKM") = "" AndAlso KeepStoreTemporaryPassword.Normalize("ABCD-EFGH-JKMNP") = "" AndAlso
              KeepStoreTemporaryPassword.Normalize("ABCD-EFGH-JKM0") = "" AndAlso KeepStoreTemporaryPassword.Normalize(Nothing) = "", "V2 forme sbagliate")

        Dim l1 As Integer = NewLogin(NewCustomer(a), "kstmp" & tag & "a")
        Dim l2 As Integer = NewLogin(NewCustomer(a), "kstmp" & tag & "b")
        Dim code As String = NewCode(l1)
        Dim msg As String = ""
        Check(Not Valid(code, a) AndAlso Not PasswordResetTokenService.CompleteReset("provvisoria:" & l1 & ":" & code.Replace("-", ""), "Nuova-123456", "Nuova-123456", msg, a) AndAlso
              Not Valid("provvisoria:" & l1 & ":" & code.Replace("-", ""), a), "O1 la provvisoria non apre la pagina da sola")
        Refused("R1 altra azienda", b, l1, code)
        Refused("R2 altro accesso", a, l2, code)
        Refused("R3 codice sbagliato", a, l1, "ABCD-EFGH-JKMN")
        Dim pending As String = NewCode(l1)
        Dim title As String = KeepStoreTemporaryPassword.TryConsume(cs, a, l1, code.ToLower())
        Check(title.Length = 43 AndAlso Valid(title, a), "T1 codice giusto: nasce il titolo")
        Check(Not Valid(title, b) AndAlso Not Valid(title, 0), "T2 il titolo vale solo sul sito della sua azienda")
        Check(Rows(l1, "CreatedBy = 'web_provvisoria' AND TIMESTAMPDIFF(SECOND, NOW(), ExpiresAt) BETWEEN 1700 AND 1800") = 1, "T3 il titolo dura 30 minuti")
        Refused("R4 secondo uso", a, l1, code)
        Refused("R5 gli altri codici sono annullati", a, l1, pending)
        Check(Not PasswordResetTokenService.CompleteReset(title, "Nuova-123456", "Nuova-123456", msg, b), "C1 POST dal sito di un'altra azienda")
        Check(Not PasswordResetTokenService.CompleteReset(title, code.ToLower(), code.ToLower(), msg, a) AndAlso msg.Contains("provvisoria") AndAlso Valid(title, a), "C2 la provvisoria non diventa la password")
        Check(PasswordResetTokenService.CompleteReset(title, "Nuova-123456", "Nuova-123456", msg, a) AndAlso Scalar("SELECT Password FROM login WHERE id = " & l1) = "Nuova-123456", "C3 nuova password salvata")
        Check(Not Valid(title, a), "C4 titolo usato una volta")

        Dim soon As String = NewCode(l1, 5)
        Dim shortTitle As String = KeepStoreTemporaryPassword.TryConsume(cs, a, l1, soon)
        Check(shortTitle <> "" AndAlso Rows(l1, "CreatedBy = 'web_provvisoria' AND UsedAt IS NULL AND RevokedAt IS NULL AND TIMESTAMPDIFF(SECOND, NOW(), ExpiresAt) BETWEEN 200 AND 300") = 1, "T4 il titolo non supera la scadenza del codice")
        Refused("R6 scaduto", a, l1, NewCode(l1, -1))
        Dim off As String = NewCode(l1)
        Exec("UPDATE login SET Abilitato = 0 WHERE id = " & l1)
        Refused("R7 accesso spento", a, l1, off)
        Exec("UPDATE login SET Abilitato = 1 WHERE id = " & l1)
        Exec("UPDATE utenti SET Abilitato = 0 WHERE Id = (SELECT UtentiId FROM login WHERE id = " & l1 & ")")
        Refused("R8 cliente disabilitato", a, l1, off)
        Exec("UPDATE utenti SET Abilitato = 1 WHERE Id = (SELECT UtentiId FROM login WHERE id = " & l1 & ")")
        Dim reset As String = Guid.NewGuid().ToString("N") & "abcdefghijk"
        Exec("INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, CreatedBy) VALUES (" & l1 & ", SHA2('" & reset & "', 256), NOW(), DATE_ADD(NOW(), INTERVAL 30 MINUTE), 'web_remind')")
        Check(PasswordResetTokenService.CompleteReset(reset, "Altra-123456", "Altra-123456", msg), "P1 il recupero di sempre funziona ancora")
        Refused("P2 password cambiata intanto: la provvisoria non vale piu", a, l1, off)

        ' Due richieste insieme: un solo titolo.
        Dim twice As String = NewCode(l2)
        Dim wins As Integer = 0
        Dim threads As New List(Of Thread)()
        For i As Integer = 1 To 6
            Dim t As New Thread(Sub()
                                    Try
                                        If KeepStoreTemporaryPassword.TryConsume(cs, a, l2, twice) <> "" Then Interlocked.Increment(wins)
                                    Catch
                                    End Try
                                End Sub)
            threads.Add(t)
            t.Start()
        Next
        For Each t As Thread In threads
            t.Join()
        Next
        Check(wins = 1 AndAlso Rows(l2, "CreatedBy = 'web_provvisoria'") = 1, "D1 sei richieste insieme, un solo titolo (" & wins & ")")
        Check(KeepStoreTemporaryPassword.HasAttemptTable(cs), "H1 tabelle presenti")
    End Sub

    Function Main(ByVal args As String()) As Integer
        Try
            tag = Guid.NewGuid().ToString("N").Substring(0, 8)
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1"
            csb.Port = 13317UI
            csb.Database = LabSchema
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Pass" & "word") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.SslMode = MySqlSslMode.Required
            csb.TlsVersion = "Tls12"
            csb.ConnectionTimeout = 8UI
            csb.Pooling = False
            cs = csb.ConnectionString
            db = Open()
            If Scalar("SELECT @@server_uuid") <> LabUuid OrElse Scalar("SELECT DATABASE()") <> LabSchema Then
                Console.WriteLine("HARNESS_ERROR not the LAB")
                Return 2
            End If
            InjectConnectionString()
            Try
                Run()
            Finally
                For Each id As Integer In Logins
                    Exec("DELETE FROM login_password_reset_tokens WHERE LoginId = " & id)
                    Exec("DELETE FROM login WHERE id = " & id)
                Next
                For Each id As Integer In Customers
                    ' Prima il cliente: un trigger vieta di cancellare l'ultimo indirizzo di un cliente che esiste.
                    Exec("DELETE FROM utenti WHERE Id = " & id)
                    Exec("DELETE FROM utentiindirizzi WHERE UtenteId = " & id)
                Next
                Check(Scalar("SELECT (SELECT COUNT(*) FROM utenti WHERE RagioneSociale LIKE 'KSP" & tag & "%') + (SELECT COUNT(*) FROM login WHERE UserName LIKE 'kstmp" & tag & "%')") = "0", "Z1 righe di prova cancellate")
                db.Close()
            End Try
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & " " & Regex.Replace(ex.Message, "[\r\n]+", " "))
            Return 2
        End Try
        Console.WriteLine("TEMPORARY_PASSWORD_LAB total=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function
End Module
