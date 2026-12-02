Imports MySql.Data.MySqlClient

' AUTH-EMAIL-UNIQUE-1A: un indirizzo e-mail per account, nella stessa azienda, per i nuovi account e per i cambi di indirizzo fatti dal sito.
' Nessun vincolo nel database: l'indirizzo vive in login e utenti e il gestionale lo riscrive (docs/decisioni/AUTH-EMAIL-UNIQUE-1A.md).
' - IsTaken: l'indirizzo di un account e quello che il sito mostra nel profilo, login.email oppure, se vuoto, utenti.Email.
' - AcquireCompanyLock / ReleaseCompanyLock: blocco MySQL per azienda e database (vale anche fra due siti IIS sullo stesso database). La connessione
'   che lo prende va aperta con WithoutPooling: alla chiusura MySQL libera il blocco anche se il rilascio esplicito non e avvenuto.
Public NotInheritable Class KeepStoreEmailUniqueness
    Private Sub New()
    End Sub

    Public Const LockTimeoutSeconds As Integer = 5
    Public Const TakenMessage As String = "Questo indirizzo email e gia usato da un altro account."
    Public Const BusyMessage As String = "Il sistema e occupato, riprova fra qualche secondo."

    Private Const LockNameSql As String = "CONCAT('ks-email-', @KsEmailCompany, '-', MD5(DATABASE()))"

    Public Shared Function Normalize(ByVal email As String) As String
        Return If(email, String.Empty).Trim().ToLower()
    End Function

    Public Shared Function WithoutPooling(ByVal connectionString As String) As String
        Dim b As New MySqlConnectionStringBuilder(connectionString)
        b.Pooling = False
        Return b.ConnectionString
    End Function

    Public Shared Function AcquireCompanyLock(ByVal conn As MySqlConnection, ByVal companyId As Integer) As Boolean
        If conn Is Nothing OrElse companyId <= 0 Then Return False
        Using cmd As New MySqlCommand("SELECT GET_LOCK(" & LockNameSql & ", @KsEmailTimeout)", conn)
            cmd.Parameters.Add("@KsEmailCompany", MySqlDbType.Int32).Value = companyId
            cmd.Parameters.Add("@KsEmailTimeout", MySqlDbType.Int32).Value = LockTimeoutSeconds
            Dim r As Object = cmd.ExecuteScalar()
            Return r IsNot Nothing AndAlso Not IsDBNull(r) AndAlso Convert.ToInt64(r) = 1
        End Using
    End Function

    ' Mai un'eccezione: e la rete di sicurezza dei Finally.
    Public Shared Sub ReleaseCompanyLock(ByVal conn As MySqlConnection, ByVal companyId As Integer)
        Try
            If conn Is Nothing OrElse conn.State <> Data.ConnectionState.Open OrElse companyId <= 0 Then Return
            Using cmd As New MySqlCommand("DO RELEASE_LOCK(" & LockNameSql & ")", conn)
                cmd.Parameters.Add("@KsEmailCompany", MySqlDbType.Int32).Value = companyId
                cmd.ExecuteNonQuery()
            End Using
        Catch
        End Try
    End Sub

    Public Shared Function IsTaken(ByVal conn As MySqlConnection, ByVal tr As MySqlTransaction, ByVal companyId As Integer, ByVal email As String, ByVal excludeLoginId As Integer) As Boolean
        Dim value As String = Normalize(email)
        If value.Length = 0 Then Return False
        Dim sql As String = "SELECT 1 FROM login l INNER JOIN utenti u ON u.id = l.UtentiId " &
                            "WHERE u.AziendeId = @KsEmailCompany AND l.id <> @KsEmailExclude " &
                            "AND TRIM(COALESCE(NULLIF(TRIM(l.email), ''), u.Email)) = @KsEmailValue LIMIT 1"
        Using cmd As New MySqlCommand(sql, conn, tr)
            cmd.Parameters.Add("@KsEmailCompany", MySqlDbType.Int32).Value = companyId
            cmd.Parameters.Add("@KsEmailExclude", MySqlDbType.Int32).Value = excludeLoginId
            cmd.Parameters.Add("@KsEmailValue", MySqlDbType.VarChar).Value = value
            Dim r As Object = cmd.ExecuteScalar()
            Return r IsNot Nothing AndAlso Not IsDBNull(r)
        End Using
    End Function
End Class
