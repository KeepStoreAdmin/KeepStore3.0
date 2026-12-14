Imports System
Imports System.Data
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports System.Text.RegularExpressions
Imports MySql.Data.MySqlClient

' NEWSLETTER-DOUBLE-OPTIN-1A. Conferma dell'indirizzo via e-mail prima del consenso alla newsletter (richiesta del PO del 30/11/2026).
' Le regole stanno nel database (routine NewsletterConfermaRichiedi / NewsletterConfermaAnnulla / NewsletterConfermaEsegui, docs/NEWSLETTER_OPTIN_DB_SCRIPTS.md):
' qui si genera il codice casuale (nel database va solo la sua impronta SHA-256), si spedisce il link e si chiama la conferma dentro una transazione.
' Il registro non contiene mai indirizzi, codici o messaggi delle eccezioni: solo esito e codice numerico.
' Dipendenze esplicite (connessione, azienda, URL del sito, marchio, invio) perche la stessa classe si prova fuori dal sito con un invio finto.
Public NotInheritable Class NewsletterConfirmationService
    Public Const ConfirmPath As String = "/newsletter-conferma.aspx"
    Public Const TokenParameter As String = "c"
    ' Solo per il testo dell'e-mail: la durata vera la decide il database (NewsletterConfermaRichiedi).
    Public Const ValidityDays As Integer = 7
    Public Const ResultSent As String = "sent"
    Public Const ResultRejected As String = "rejected"
    Public Const ResultLimited As String = "limited"
    Public Const ResultFailed As String = "failed"
    ' Esiti della conferma (oltre all'Id positivo dell'iscrizione): -1 non valido o annullato, -2 gia usato, -3 scaduto, -5 disiscritto dopo la richiesta, -9 errore tecnico.
    Public Const ConfirmTechnicalError As Integer = -9
    Private Const LogArea As String = "newsletter-conferma"
    Private Const TokenBytesLength As Integer = 32
    Private Const LockWaitSeconds As Integer = 5
    Private Shared ReadOnly TokenPattern As New Regex("^[A-Za-z0-9_-]{43}$", RegexOptions.CultureInvariant)

    Private Sub New()
    End Sub

    ' Emissione: richiesta nel database (transazione propria sulla connessione aperta del chiamante), poi l'e-mail con il link.
    ' Se l'invio non riesce si annulla SOLO questa richiesta. Restituisce sent / rejected / limited / failed.
    Public Shared Function RequestConfirmation(ByVal conn As MySqlConnection,
                                               ByVal companyId As Integer,
                                               ByVal email As String,
                                               ByVal displayName As String,
                                               ByVal siteBaseUrl As String,
                                               ByVal brand As KeepStoreEmailBrandInfo,
                                               ByVal delivery As ITenantEmailDeliveryService) As String
        Dim baseUri As Uri = Nothing
        If conn Is Nothing OrElse conn.State <> ConnectionState.Open OrElse companyId <= 0 OrElse String.IsNullOrWhiteSpace(email) OrElse delivery Is Nothing OrElse
           Not Uri.TryCreate(Convert.ToString(siteBaseUrl), UriKind.Absolute, baseUri) OrElse
           Not (baseUri.Scheme = Uri.UriSchemeHttps OrElse baseUri.Scheme = Uri.UriSchemeHttp) Then
            Log(ResultRejected, "input")
            Return ResultRejected
        End If

        Dim token As String = NewToken()
        Dim tokenHash As String = Sha256Hex(token)
        Dim requestId As Integer = 0
        Dim tx As MySqlTransaction = Nothing
        Try
            tx = conn.BeginTransaction()
            Using cmd As New MySqlCommand("NewsletterConfermaRichiedi", conn, tx)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.Parameters.AddWithValue("?parAziendeId", companyId)
                cmd.Parameters.AddWithValue("?parEmail", email.Trim())
                cmd.Parameters.AddWithValue("?parCodiceHash", tokenHash)
                cmd.Parameters.AddWithValue("?parOrigine", "registrazione_web")
                cmd.Parameters.Add("?parRetVal", MySqlDbType.Int32).Direction = ParameterDirection.Output
                cmd.ExecuteNonQuery()
                Integer.TryParse(Convert.ToString(cmd.Parameters("?parRetVal").Value, CultureInfo.InvariantCulture), requestId)
            End Using
            If requestId > 0 Then tx.Commit() Else tx.Rollback()
        Catch ex As Exception
            Log(ResultFailed, FailureCode(ex))
            SafeRollback(tx)
            Return ResultFailed
        Finally
            If tx IsNot Nothing Then tx.Dispose()
        End Try

        If requestId = -4 Then
            Log(ResultLimited, "-4")
            Return ResultLimited
        End If
        If requestId <= 0 Then
            Log(ResultRejected, requestId.ToString(CultureInfo.InvariantCulture))
            Return ResultRejected
        End If

        Dim confirmUrl As String = baseUri.GetLeftPart(UriPartial.Authority) & ConfirmPath & "?" & TokenParameter & "=" & token
        Dim companyName As String = If(brand Is Nothing, String.Empty, Convert.ToString(brand.CompanyName))
        Dim rendered As KeepStoreEmailRenderResult = KeepStoreNewsletterEmailMessages.RenderConfirmation(brand, displayName, confirmUrl, ValidityDays)
        Dim request As New TenantEmailDeliveryRequest() With {
            .AziendaId = companyId,
            .CorrelationId = "newsletter-" & Guid.NewGuid().ToString("N"),
            .Classification = TenantEmailMessageClassifications.NewsletterConfirmation,
            .Subject = KeepStoreEmailSubjects.NewsletterConfirmation(companyName),
            .HtmlBody = rendered.HtmlBody,
            .PlainTextBody = rendered.PlainTextBody
        }
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = email.Trim(), .DisplayName = Convert.ToString(displayName)})

        Dim result As EmailDeliveryResult = Nothing
        Try
            result = delivery.Deliver(request)
        Catch ex As Exception
            result = Nothing
        End Try
        If result Is Nothing OrElse result.Status <> EmailTransportOperationStatus.Succeeded Then
            CancelRequest(conn, companyId, tokenHash)
            Log(ResultFailed, If(result Is Nothing, "EMAIL_TRANSPORT_RESULT_NULL", SafeCode(result.Code)))
            Return ResultFailed
        End If

        Log(ResultSent, "ok")
        Return ResultSent
    End Function

    ' Conferma (pagina newsletter-conferma.aspx, solo con il POST del pulsante): transazione, COMMIT solo con esito positivo.
    Public Shared Function Confirm(ByVal connectionString As String, ByVal companyId As Integer, ByVal token As String) As Integer
        If companyId <= 0 OrElse Not IsWellFormedToken(token) Then Return -1
        Dim tokenHash As String = Sha256Hex(token)
        Try
            Using conn As New MySqlConnection(WithoutPooling(connectionString))
                conn.Open()
                ' attesa del blocco breve (5 s), poi rimessa com'era: con il pool la connessione torna ad altri (come PasswordResetTokenIssuance)
                Dim previousWait As Integer = 0
                Using readWait As New MySqlCommand("SELECT @@SESSION.innodb_lock_wait_timeout", conn)
                    previousWait = Convert.ToInt32(readWait.ExecuteScalar(), CultureInfo.InvariantCulture)
                End Using
                Using setWait As New MySqlCommand("SET SESSION innodb_lock_wait_timeout = " & LockWaitSeconds.ToString(CultureInfo.InvariantCulture), conn)
                    setWait.ExecuteNonQuery()
                End Using
                Try
                    Return ConfirmInTransaction(conn, companyId, tokenHash)
                Finally
                    Try
                        Using restoreWait As New MySqlCommand("SET SESSION innodb_lock_wait_timeout = " & previousWait.ToString(CultureInfo.InvariantCulture), conn)
                            restoreWait.ExecuteNonQuery()
                        End Using
                    Catch
                    End Try
                End Try
            End Using
        Catch ex As Exception
            Log(ResultFailed, FailureCode(ex))
            Return ConfirmTechnicalError
        End Try
    End Function

    ' SITE-DB-POOLING-1B: Confirm changes innodb_lock_wait_timeout on its connection; it never comes from the pool, so the
    ' session change cannot reach other requests even if the restore fails.
    Private Shared Function WithoutPooling(ByVal connectionString As String) As String
        Dim builder As New MySqlConnectionStringBuilder(connectionString)
        builder.Pooling = False
        Return builder.ConnectionString
    End Function

    Private Shared Function ConfirmInTransaction(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal tokenHash As String) As Integer
        Dim tx As MySqlTransaction = conn.BeginTransaction()
        Try
            Dim outcome As Integer = -1
            Using cmd As New MySqlCommand("NewsletterConfermaEsegui", conn, tx)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.Parameters.AddWithValue("?parAziendeId", companyId)
                cmd.Parameters.AddWithValue("?parCodiceHash", tokenHash)
                cmd.Parameters.Add("?parRetVal", MySqlDbType.Int32).Direction = ParameterDirection.Output
                cmd.ExecuteNonQuery()
                If Not Integer.TryParse(Convert.ToString(cmd.Parameters("?parRetVal").Value, CultureInfo.InvariantCulture), outcome) Then outcome = -1
            End Using
            If outcome > 0 Then
                tx.Commit()
                Log("confirmed", "ok")
            Else
                tx.Rollback()
                Log("refused", outcome.ToString(CultureInfo.InvariantCulture))
            End If
            Return outcome
        Catch
            SafeRollback(tx)
            Throw
        Finally
            tx.Dispose()
        End Try
    End Function

    Public Shared Function IsWellFormedToken(ByVal token As String) As Boolean
        Return token IsNot Nothing AndAlso TokenPattern.IsMatch(token)
    End Function

    Private Shared Sub CancelRequest(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal tokenHash As String)
        Try
            Using cmd As New MySqlCommand("NewsletterConfermaAnnulla", conn)
                cmd.CommandType = CommandType.StoredProcedure
                cmd.Parameters.AddWithValue("?parAziendeId", companyId)
                cmd.Parameters.AddWithValue("?parCodiceHash", tokenHash)
                cmd.Parameters.Add("?parRetVal", MySqlDbType.Int32).Direction = ParameterDirection.Output
                cmd.ExecuteNonQuery()
            End Using
        Catch ex As Exception
            Log("cancel-failed", FailureCode(ex))
        End Try
    End Sub

    Private Shared Sub SafeRollback(ByVal tx As MySqlTransaction)
        Try
            If tx IsNot Nothing AndAlso tx.Connection IsNot Nothing Then tx.Rollback()
        Catch
        End Try
    End Sub

    Private Shared Function NewToken() As String
        Dim bytes(TokenBytesLength - 1) As Byte
        Using rng As New RNGCryptoServiceProvider()
            rng.GetBytes(bytes)
        End Using
        Return Convert.ToBase64String(bytes).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
    End Function

    Public Shared Function Sha256Hex(ByVal value As String) As String
        Using sha As SHA256 = SHA256.Create()
            Dim hash As Byte() = sha.ComputeHash(Encoding.UTF8.GetBytes(Convert.ToString(value)))
            Dim sb As New StringBuilder(hash.Length * 2)
            For Each b As Byte In hash
                sb.Append(b.ToString("x2", CultureInfo.InvariantCulture))
            Next
            Return sb.ToString()
        End Using
    End Function

    Private Shared Function FailureCode(ByVal ex As Exception) As String
        Dim mysqlEx As MySqlException = TryCast(ex, MySqlException)
        If mysqlEx IsNot Nothing Then Return mysqlEx.Number.ToString(CultureInfo.InvariantCulture)
        Return ex.GetType().Name
    End Function

    Private Shared Function SafeCode(ByVal code As String) As String
        Return Regex.Replace(Convert.ToString(code), "[^A-Za-z0-9_.-]", "_")
    End Function

    Private Shared Sub Log(ByVal result As String, ByVal code As String)
        Try
            KeepStoreLog.Info(LogArea, "result=" & result & " code=" & SafeCode(code))
        Catch
        End Try
    End Sub
End Class
