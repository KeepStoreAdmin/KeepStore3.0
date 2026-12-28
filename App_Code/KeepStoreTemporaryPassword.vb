Option Strict On
Option Explicit On

Imports System
Imports System.Data
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports MySql.Data.MySqlClient

' SITE-TEMPORARY-PASSWORD-1A. Password provvisoria: la crea il gestionale (Clienti e Fornitori, «Accesso web»), il cliente la scrive al posto della password.
' Non apre nessuna sessione: porta soltanto alla pagina della nuova password. Vale 24 ore e una volta sola.
' Il codice e una riga di login_password_reset_tokens con origine «gestionale_provvisoria», NON annullata: cosi ogni annullo che gia esiste (cambio password,
' accesso spento, recupero nuovo) vale anche per lei. La pagina della password la esclude per origine (PasswordResetTokenService).
' Regola comune col gestionale (ClientiFornitori.vb), non cambiarla da una parte sola: 12 segni di Alphabet mostrati 4-4-4;
' impronta = SHA-256 esadecimale minuscola di "provvisoria:<LoginId>:<codice maiuscolo senza spazi e trattini>".
' Il registro non contiene mai codici, impronte o nomi.
Public NotInheritable Class KeepStoreTemporaryPassword
    Private Sub New()
    End Sub

    Public Const OriginCode As String = "gestionale_provvisoria"
    Public Const OriginTitle As String = "web_provvisoria"
    Public Const Alphabet As String = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    Public Const CodeLength As Integer = 12
    Public Const TitleMinutes As Integer = 30

    ' Da aggiungere alle letture del codice di pagina (alias t = codice, l = accesso): la provvisoria non apre mai la pagina da sola e il titolo che ne nasce
    ' vale solo sul sito della sua azienda.
    Public Const PageCondition As String = "COALESCE(t.CreatedBy,'')<>'" & OriginCode & "' AND (COALESCE(t.CreatedBy,'')<>'" & OriginTitle &
        "' OR (SELECT c.AziendeId FROM utenti c WHERE c.Id=l.UtentiId)=@companyId)"

    ' Vuota se quello che e stato scritto non puo essere una password provvisoria: in quel caso non si tocca il database.
    Public Shared Function Normalize(ByVal typed As String) As String
        If typed Is Nothing OrElse typed.Length > 40 Then Return String.Empty
        Dim builder As New StringBuilder(CodeLength)
        For Each ch As Char In typed
            If Char.IsWhiteSpace(ch) OrElse ch = "-"c Then Continue For
            Dim upper As Char = Char.ToUpperInvariant(ch)
            If Alphabet.IndexOf(upper) < 0 Then Return String.Empty
            builder.Append(upper)
        Next
        Return If(builder.Length = CodeLength, builder.ToString(), String.Empty)
    End Function

    Public Shared Function CodeHash(ByVal loginId As Integer, ByVal normalizedCode As String) As String
        Return Sha256Hex("provvisoria:" & loginId.ToString(CultureInfo.InvariantCulture) & ":" & normalizedCode)
    End Function

    ' Consuma il codice e fa nascere il titolo per la pagina della nuova password, tutto in una transazione. Vuoto = codice non buono.
    ' Un errore del database si propaga dopo l'annullo: il codice resta buono e chi chiama lo registra senza testo.
    Public Shared Function TryConsume(ByVal connectionString As String, ByVal companyId As Integer, ByVal loginId As Integer, ByVal typed As String) As String
        Dim code As String = Normalize(typed)
        If code.Length = 0 OrElse companyId <= 0 OrElse loginId <= 0 Then Return String.Empty
        Dim hash As String = CodeHash(loginId, code)
        Using conn As New MySqlConnection(connectionString)
            conn.Open()
            Using tx As MySqlTransaction = conn.BeginTransaction()
                ' Prima l'accesso, poi i codici: lo stesso ordine di PasswordResetTokenIssuance e del gestionale.
                Using cmd As New MySqlCommand("SELECT l.id FROM login l WHERE l.id=@loginId AND l.Abilitato=1 " &
                                              "AND (SELECT u.Id FROM utenti u WHERE u.Id=l.UtentiId AND u.Abilitato=1 AND u.AziendeId=@companyId) IS NOT NULL FOR UPDATE", conn, tx)
                    cmd.Parameters.Add("@loginId", MySqlDbType.Int32).Value = loginId
                    cmd.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                    If cmd.ExecuteScalar() Is Nothing Then
                        tx.Rollback()
                        Return String.Empty
                    End If
                End Using
                Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET UsedAt=NOW() WHERE TokenHash=@hash AND LoginId=@loginId AND CreatedBy=@origin " &
                                              "AND UsedAt IS NULL AND RevokedAt IS NULL AND ExpiresAt >= NOW()", conn, tx)
                    cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = hash
                    cmd.Parameters.Add("@loginId", MySqlDbType.Int32).Value = loginId
                    cmd.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginCode
                    If cmd.ExecuteNonQuery() <> 1 Then
                        tx.Rollback()
                        Return String.Empty
                    End If
                End Using
                Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET RevokedAt=NOW() WHERE LoginId=@loginId AND UsedAt IS NULL AND RevokedAt IS NULL", conn, tx)
                    cmd.Parameters.Add("@loginId", MySqlDbType.Int32).Value = loginId
                    cmd.ExecuteNonQuery()
                End Using
                Dim title As String = NewTitle()
                Using cmd As New MySqlCommand("INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, CreatedBy) " &
                                              "SELECT t.LoginId, @titleHash, NOW(), LEAST(t.ExpiresAt, DATE_ADD(NOW(), INTERVAL " & TitleMinutes.ToString(CultureInfo.InvariantCulture) & " MINUTE)), @origin " &
                                              "FROM login_password_reset_tokens t WHERE t.TokenHash=@hash", conn, tx)
                    cmd.Parameters.Add("@titleHash", MySqlDbType.VarChar, 64).Value = Sha256Hex(title)
                    cmd.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginTitle
                    cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = hash
                    If cmd.ExecuteNonQuery() <> 1 Then Throw New InvalidOperationException("TEMPORARY_PASSWORD_TITLE_NOT_CREATED")
                End Using
                tx.Commit()
                Return title
            End Using
        End Using
    End Function

    ' La password definitiva non puo essere la provvisoria di questo accesso, nemmeno una vecchia: qualcun altro l'ha letta.
    Public Shared Function IsOwnCode(ByVal conn As MySqlConnection, ByVal tx As MySqlTransaction, ByVal loginId As Integer, ByVal newPassword As String) As Boolean
        Dim code As String = Normalize(newPassword)
        If code.Length = 0 Then Return False
        Using cmd As New MySqlCommand("SELECT COUNT(*) FROM login_password_reset_tokens WHERE TokenHash=@hash AND LoginId=@loginId AND CreatedBy=@origin", conn, tx)
            cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = CodeHash(loginId, code)
            cmd.Parameters.Add("@loginId", MySqlDbType.Int32).Value = loginId
            cmd.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginCode
            Return Convert.ToInt32(cmd.ExecuteScalar(), CultureInfo.InvariantCulture) > 0
        End Using
    End Function

    ' Il codice si prova solo dietro il limite dei tentativi: senza la sua tabella la funzione non si usa.
    Public Shared Function HasAttemptTable(ByVal connectionString As String) As Boolean
        Using conn As New MySqlConnection(connectionString)
            conn.Open()
            Using cmd As New MySqlCommand("SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME IN ('login_attempt_limits','login_password_reset_tokens')", conn)
                Return Convert.ToInt32(cmd.ExecuteScalar(), CultureInfo.InvariantCulture) = 2
            End Using
        End Using
    End Function

    Private Shared Function NewTitle() As String
        Dim bytes(31) As Byte
        Using rng As New RNGCryptoServiceProvider()
            rng.GetBytes(bytes)
        End Using
        Return Convert.ToBase64String(bytes).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
    End Function

    Private Shared Function Sha256Hex(ByVal value As String) As String
        Using sha As SHA256 = SHA256.Create()
            Dim builder As New StringBuilder(64)
            For Each b As Byte In sha.ComputeHash(Encoding.UTF8.GetBytes(value))
                builder.Append(b.ToString("x2", CultureInfo.InvariantCulture))
            Next
            Return builder.ToString()
        End Using
    End Function
End Class
