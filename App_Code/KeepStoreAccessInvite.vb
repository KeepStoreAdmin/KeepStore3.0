Imports System
Imports System.Data
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports System.Text.RegularExpressions
Imports MySql.Data.MySqlClient

' UTENTI-INVITO-ACCESSO-1A. Invito al cliente a scegliere la password: lo chiede il gestionale (Clienti e Fornitori, «Accesso web»), lo spedisce il sito.
' Il gestionale lascia in login_password_reset_tokens un biglietto casuale che vale pochi minuti, gia annullato alla nascita (RevokedAt): cosi la pagina
' della password non lo accetta mai. Il sito lo consuma una volta sola, rilegge tutto dal database, fa nascere il codice vero con
' PasswordResetTokenIssuance.TryIssue (blocco dell'accesso e confronto dell'e-mail) e spedisce il link.
' CreatedBy dice a che punto e l'invito: gestionale_invito = codice nato, gestionale_inviato = accettato dal server di posta.
' Il registro non contiene mai indirizzi, nomi utente, codici o messaggi delle eccezioni.
' Dipendenze esplicite (connessione, azienda, URL del sito, marchio, invio) perche la stessa classe si prova fuori dal sito con un invio finto.
Public NotInheritable Class KeepStoreAccessInvite
    Public Const PasswordPath As String = "/resetpassword.aspx"
    Public Const ValidityDays As Integer = 3
    Public Const OriginTicket As String = "gestionale_richiesta"
    Public Const OriginIssued As String = "gestionale_invito"
    Public Const OriginSent As String = "gestionale_inviato"
    ' SITE-SIGNUP-NOTICES-1A: avviso al cliente approvato. Il biglietto non diventa mai un codice; dopo la spedizione cambia origine e il gestionale lo legge.
    Public Const OriginApprovalTicket As String = "gestionale_avviso"
    Public Const OriginApprovalSent As String = "gestionale_avvisato"
    Public Const ApprovalHashPrefix As String = "avviso:"
    Public Const LoginPath As String = "/login.aspx"

    ' Esiti: il gestionale li conosce per nome (ClientiFornitori.vb), non cambiarli da una parte sola.
    Public Const ResultSent As String = "spedito"
    Public Const ResultInvalid As String = "non_valido"
    Public Const ResultAccessOff As String = "accesso_spento"
    Public Const ResultManyAccesses As String = "accesso_doppio"
    Public Const ResultSharedName As String = "nome_doppio"
    Public Const ResultNoPriceList As String = "senza_listino"
    Public Const ResultNoEmail As String = "email_mancante"
    Public Const ResultEmailChanged As String = "email_cambiata"
    Public Const ResultMailFailed As String = "posta_non_partita"
    Public Const ResultNotApproved As String = "non_approvato"
    Public Const ResultError As String = "errore"

    Private Const LogArea As String = "invito-accesso"
    Private Const TokenBytesLength As Integer = 32
    Private Shared ReadOnly BodyPattern As New Regex("\Abiglietto=([A-Za-z0-9_-]{43})&destinatario=([0-9a-f]{64})\z", RegexOptions.CultureInvariant)

    Private Shared ReadOnly ApprovalBodyPattern As New Regex("\Aavviso=([A-Za-z0-9_-]{43})&destinatario=([0-9a-f]{64})\z", RegexOptions.CultureInvariant)

    Private Class InviteAccount
        Public Property LoginId As Integer
        Public Property CustomerId As Integer
        Public Property UserName As String
        Public Property Email As String
        Public Property DisplayName As String
        Public Property CompanyId As Integer
        Public Property PriceListId As Integer
        Public Property Enabled As Boolean
        Public Property CanOrder As Boolean
    End Class

    Private Sub New()
    End Sub

    Public Shared Function IsInviteOrigin(ByVal createdBy As String) As Boolean
        Return String.Equals(createdBy, OriginIssued, StringComparison.Ordinal) OrElse String.Equals(createdBy, OriginSent, StringComparison.Ordinal)
    End Function

    Public Shared Function TryParseBody(ByVal body As String, ByRef ticket As String, ByRef recipientHash As String) As Boolean
        Return TryParse(BodyPattern, body, ticket, recipientHash)
    End Function

    Public Shared Function TryParseApprovalBody(ByVal body As String, ByRef ticket As String, ByRef recipientHash As String) As Boolean
        Return TryParse(ApprovalBodyPattern, body, ticket, recipientHash)
    End Function

    Private Shared Function TryParse(ByVal pattern As Regex, ByVal body As String, ByRef ticket As String, ByRef recipientHash As String) As Boolean
        ticket = String.Empty
        recipientHash = String.Empty
        Dim match As Match = pattern.Match(If(body, String.Empty))
        If Not match.Success Then Return False
        ticket = match.Groups(1).Value
        recipientHash = match.Groups(2).Value
        Return True
    End Function

    ' Impronta dell'indirizzo confermato dall'operatore: stessa regola nel gestionale (spazi attorno e maiuscole non contano).
    Public Shared Function RecipientHash(ByVal email As String) As String
        Return Sha256Hex(If(email, String.Empty).Trim().ToUpperInvariant())
    End Function

    ' conn: aperta, SENZA pool (TryIssue cambia l'attesa dei blocchi della sessione) e senza transazioni in corso.
    Public Shared Function Send(ByVal conn As MySqlConnection,
                                ByVal companyId As Integer,
                                ByVal ticket As String,
                                ByVal confirmedRecipientHash As String,
                                ByVal siteBaseUrl As String,
                                ByVal brand As KeepStoreEmailBrandInfo,
                                ByVal delivery As ITenantEmailDeliveryService) As String
        Dim baseUri As Uri = Nothing
        If conn Is Nothing OrElse conn.State <> ConnectionState.Open OrElse companyId <= 0 OrElse delivery Is Nothing OrElse
           Not Uri.TryCreate(Convert.ToString(siteBaseUrl), UriKind.Absolute, baseUri) OrElse
           Not (baseUri.Scheme = Uri.UriSchemeHttps OrElse baseUri.Scheme = Uri.UriSchemeHttp) Then
            Return Finish(ResultError, "input")
        End If

        Dim tokenHash As String = String.Empty
        Dim issued As Boolean = False
        Try
            Dim loginId As Integer = ClaimTicket(conn, Sha256Hex(If(ticket, String.Empty)))
            If loginId <= 0 Then Return Finish(ResultInvalid, "ticket")

            Dim account As InviteAccount = LoadAccount(conn, loginId)
            If account Is Nothing OrElse account.CompanyId <> companyId Then Return Finish(ResultInvalid, "company")
            Dim refusal As String = RefusalOf(conn, companyId, account, confirmedRecipientHash)
            If refusal.Length > 0 Then Return Finish(refusal, "refused")

            Dim token As String = NewToken()
            tokenHash = Sha256Hex(token)
            If Not PasswordResetTokenIssuance.TryIssue(conn, account.LoginId, account.Email, tokenHash, Nothing, Nothing) Then
                Return Finish(ResultEmailChanged, "issue")
            End If
            issued = True
            ' Il codice nasce come quello del recupero (30 minuti): diventa un invito PRIMA della spedizione, altrimenti il messaggio prometterebbe una durata falsa.
            If Not PromoteToInvite(conn, tokenHash) Then
                RevokeOnly(conn, tokenHash)
                Return Finish(ResultError, "promote")
            End If

            Dim deliveryCode As String = String.Empty
            If Not Deliver(companyId, account, token, baseUri, brand, delivery, deliveryCode) Then
                RevokeOnly(conn, tokenHash)
                Return Finish(ResultMailFailed, deliveryCode)
            End If
        Catch ex As Exception
            If issued Then RevokeOnly(conn, tokenHash)
            Return Finish(ResultError, FailureCode(ex))
        End Try

        ' Da qui l'e-mail e partita: un errore non annulla piu niente.
        Try
            MarkSent(conn, tokenHash)
        Catch ex As Exception
            Log("mark-failed", FailureCode(ex))
        End Try
        Return Finish(ResultSent, "ok")
    End Function

    ' Il cliente appena approvato puo ordinare: stesse condizioni dell'invito, piu il permesso di ordinare riletto adesso. Nessun codice nasce, si annulla o si conta.
    Public Shared Function SendApproval(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal ticket As String, ByVal confirmedRecipientHash As String,
                                        ByVal siteBaseUrl As String, ByVal brand As KeepStoreEmailBrandInfo, ByVal delivery As ITenantEmailDeliveryService) As String
        Dim baseUri As Uri = Nothing
        If conn Is Nothing OrElse conn.State <> ConnectionState.Open OrElse companyId <= 0 OrElse delivery Is Nothing OrElse
           Not Uri.TryCreate(Convert.ToString(siteBaseUrl), UriKind.Absolute, baseUri) OrElse
           Not (baseUri.Scheme = Uri.UriSchemeHttps OrElse baseUri.Scheme = Uri.UriSchemeHttp) Then
            Return Finish(ResultError, "approval-input")
        End If
        Dim ticketHash As String = Sha256Hex(ApprovalHashPrefix & If(ticket, String.Empty))
        Try
            Dim loginId As Integer = ClaimApproval(conn, ticketHash, companyId)
            If loginId <= 0 Then Return Finish(ResultInvalid, "approval-ticket")
            Dim account As InviteAccount = LoadAccount(conn, loginId)
            If account Is Nothing OrElse account.CompanyId <> companyId Then Return Finish(ResultInvalid, "approval-company")
            If Not account.CanOrder Then Return Finish(ResultNotApproved, "approval-refused")
            Dim refusal As String = RefusalOf(conn, companyId, account, confirmedRecipientHash)
            If refusal.Length > 0 Then Return Finish(refusal, "approval-refused")
            Dim code As String = String.Empty
            If Not DeliverMessage(delivery, ApprovalMessage(companyId, account, baseUri, brand), code) Then Return Finish(ResultMailFailed, code)
        Catch ex As Exception
            Return Finish(ResultError, FailureCode(ex))
        End Try
        ' Da qui l'e-mail e partita: un errore non cambia piu l'esito.
        Try
            Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET CreatedBy = @sent WHERE TokenHash = @hash AND CreatedBy = @origin", conn)
                cmd.Parameters.Add("@sent", MySqlDbType.VarChar, 50).Value = OriginApprovalSent
                cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = ticketHash
                cmd.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginApprovalTicket
                cmd.ExecuteNonQuery()
            End Using
        Catch ex As Exception
            Log("approval-mark-failed", FailureCode(ex))
        End Try
        Return Finish(ResultSent, "approval-ok")
    End Function

    ' Vale solo un biglietto nato annullato: un codice vero, che la pagina della password accetta, qui non passa mai.
    Private Shared Function ClaimApproval(ByVal conn As MySqlConnection, ByVal ticketHash As String, ByVal companyId As Integer) As Integer
        Using claim As New MySqlCommand("UPDATE login_password_reset_tokens t INNER JOIN login l ON l.id = t.LoginId INNER JOIN utenti u ON u.Id = l.UtentiId SET t.UsedAt = NOW() " &
                                        "WHERE t.TokenHash = @hash AND t.CreatedBy = @origin AND u.AziendeId = @companyId AND t.RevokedAt IS NOT NULL AND t.UsedAt IS NULL AND t.ExpiresAt >= NOW()", conn)
            claim.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = ticketHash
            claim.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginApprovalTicket
            claim.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            If claim.ExecuteNonQuery() <> 1 Then Return 0
        End Using
        Return LoginOf(conn, ticketHash)
    End Function

    Private Shared Function ApprovalMessage(ByVal companyId As Integer, ByVal account As InviteAccount, ByVal baseUri As Uri, ByVal brand As KeepStoreEmailBrandInfo) As TenantEmailDeliveryRequest
        Dim rendered As KeepStoreEmailRenderResult = KeepStorePasswordEmailMessages.RenderAccountApproved(brand, account.DisplayName, account.UserName, baseUri.GetLeftPart(UriPartial.Authority) & LoginPath)
        Dim request As New TenantEmailDeliveryRequest() With {
            .AziendaId = companyId,
            .CorrelationId = "approval-" & Guid.NewGuid().ToString("N"),
            .Classification = "ACCOUNT_APPROVED",
            .Subject = KeepStoreEmailSubjects.AccountApproved(If(brand Is Nothing, String.Empty, brand.CompanyName)),
            .HtmlBody = rendered.HtmlBody,
            .PlainTextBody = rendered.PlainTextBody
        }
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = account.Email, .DisplayName = account.DisplayName})
        Return request
    End Function

    ' Consumo in un colpo solo: di due richieste con lo stesso biglietto ne passa una. 0 = biglietto sconosciuto, usato, scaduto o di altra origine.
    Private Shared Function ClaimTicket(ByVal conn As MySqlConnection, ByVal ticketHash As String) As Integer
        Using claim As New MySqlCommand("UPDATE login_password_reset_tokens SET UsedAt = NOW() WHERE TokenHash = @hash AND CreatedBy = @origin AND UsedAt IS NULL AND ExpiresAt >= NOW()", conn)
            claim.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = ticketHash
            claim.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginTicket
            If claim.ExecuteNonQuery() <> 1 Then Return 0
        End Using
        Return LoginOf(conn, ticketHash)
    End Function

    Private Shared Function LoginOf(ByVal conn As MySqlConnection, ByVal ticketHash As String) As Integer
        Using read As New MySqlCommand("SELECT LoginId FROM login_password_reset_tokens WHERE TokenHash = @hash", conn)
            read.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = ticketHash
            Return ToInt(read.ExecuteScalar())
        End Using
    End Function

    Private Shared Function LoadAccount(ByVal conn As MySqlConnection, ByVal loginId As Integer) As InviteAccount
        Using cmd As New MySqlCommand("SELECT l.id, l.UtentiId, l.UserName, l.email, l.CognomeNome, l.Abilitato, u.Abilitato AS UtenteAbilitato, u.AziendeId, u.Listino, u.CanOrder " &
                                      "FROM login l INNER JOIN utenti u ON u.Id = l.UtentiId WHERE l.id = @loginId", conn)
            cmd.Parameters.Add("@loginId", MySqlDbType.Int32).Value = loginId
            Using reader As MySqlDataReader = cmd.ExecuteReader()
                If Not reader.Read() Then Return Nothing
                Dim account As New InviteAccount()
                account.LoginId = ToInt(reader("id"))
                account.CustomerId = ToInt(reader("UtentiId"))
                account.UserName = Convert.ToString(reader("UserName"))
                account.Email = Convert.ToString(reader("email")).Trim()
                account.DisplayName = Convert.ToString(reader("CognomeNome")).Trim()
                account.CompanyId = ToInt(reader("AziendeId"))
                account.PriceListId = ToInt(reader("Listino"))
                account.CanOrder = ToInt(reader("CanOrder")) = 1
                account.Enabled = ToInt(reader("Abilitato")) = 1 AndAlso ToInt(reader("UtenteAbilitato")) = 1
                Return account
            End Using
        End Using
    End Function

    ' Le stesse condizioni con cui login.aspx fa entrare: un invito che porta a un accesso rifiutato non parte.
    Private Shared Function RefusalOf(ByVal conn As MySqlConnection, ByVal companyId As Integer, ByVal account As InviteAccount, ByVal confirmedRecipientHash As String) As String
        If Not account.Enabled Then Return ResultAccessOff
        If account.PriceListId <= 0 Then Return ResultNoPriceList
        If Not IsMailbox(account.Email) Then Return ResultNoEmail
        If Not String.Equals(RecipientHash(account.Email), confirmedRecipientHash, StringComparison.Ordinal) Then Return ResultEmailChanged
        Using cmd As New MySqlCommand("SELECT COUNT(*) FROM login WHERE UtentiId = @customerId", conn)
            cmd.Parameters.Add("@customerId", MySqlDbType.Int32).Value = account.CustomerId
            If ToInt(cmd.ExecuteScalar()) <> 1 Then Return ResultManyAccesses
        End Using
        If account.UserName.Trim().Length = 0 Then Return ResultSharedName
        ' login.aspx prende il primo accesso con quel nome, anche spento. Non si conta su vlogin: la vista ripete l'accesso per ogni indirizzo del cliente.
        Using cmd As New MySqlCommand("SELECT COUNT(*) FROM login l INNER JOIN utenti u ON u.Id = l.UtentiId WHERE u.AziendeId = @companyId AND UPPER(l.UserName) = UPPER(@userName)", conn)
            cmd.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            cmd.Parameters.Add("@userName", MySqlDbType.VarChar, 50).Value = account.UserName
            If ToInt(cmd.ExecuteScalar()) <> 1 Then Return ResultSharedName
        End Using
        Return String.Empty
    End Function

    Private Shared Function PromoteToInvite(ByVal conn As MySqlConnection, ByVal tokenHash As String) As Boolean
        Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET CreatedBy = @origin, ExpiresAt = DATE_ADD(CreatedAt, INTERVAL @days DAY) WHERE TokenHash = @hash AND UsedAt IS NULL AND RevokedAt IS NULL", conn)
            cmd.Parameters.Add("@origin", MySqlDbType.VarChar, 50).Value = OriginIssued
            cmd.Parameters.Add("@days", MySqlDbType.Int32).Value = ValidityDays
            cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = tokenHash
            Return cmd.ExecuteNonQuery() = 1
        End Using
    End Function

    Private Shared Sub MarkSent(ByVal conn As MySqlConnection, ByVal tokenHash As String)
        Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET CreatedBy = @sent WHERE TokenHash = @hash AND CreatedBy = @issued", conn)
            cmd.Parameters.Add("@sent", MySqlDbType.VarChar, 50).Value = OriginSent
            cmd.Parameters.Add("@issued", MySqlDbType.VarChar, 50).Value = OriginIssued
            cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = tokenHash
            cmd.ExecuteNonQuery()
        End Using
    End Sub

    ' Solo il codice di questo invito: uno piu recente, gia nella casella del cliente, resta valido.
    Private Shared Sub RevokeOnly(ByVal conn As MySqlConnection, ByVal tokenHash As String)
        Try
            Using cmd As New MySqlCommand("UPDATE login_password_reset_tokens SET RevokedAt = NOW() WHERE TokenHash = @hash AND UsedAt IS NULL AND RevokedAt IS NULL", conn)
                cmd.Parameters.Add("@hash", MySqlDbType.VarChar, 64).Value = tokenHash
                cmd.ExecuteNonQuery()
            End Using
        Catch ex As Exception
            Log("revoke-failed", FailureCode(ex))
        End Try
    End Sub

    Private Shared Function Deliver(ByVal companyId As Integer, ByVal account As InviteAccount, ByVal token As String, ByVal baseUri As Uri,
                                    ByVal brand As KeepStoreEmailBrandInfo, ByVal delivery As ITenantEmailDeliveryService, ByRef code As String) As Boolean
        Dim passwordUrl As String = baseUri.GetLeftPart(UriPartial.Authority) & PasswordPath & "?token=" & token
        Dim companyName As String = If(brand Is Nothing, String.Empty, Convert.ToString(brand.CompanyName))
        Dim rendered As KeepStoreEmailRenderResult = KeepStorePasswordEmailMessages.RenderAccessInvite(brand, account.DisplayName, account.UserName, passwordUrl, ValidityDays)
        Dim request As New TenantEmailDeliveryRequest() With {
            .AziendaId = companyId,
            .CorrelationId = "access-invite-" & Guid.NewGuid().ToString("N"),
            .Classification = TenantEmailMessageClassifications.AccountInvite,
            .Subject = KeepStoreEmailSubjects.AccessInvite(companyName),
            .HtmlBody = rendered.HtmlBody,
            .PlainTextBody = rendered.PlainTextBody
        }
        request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = account.Email, .DisplayName = account.DisplayName})
        Return DeliverMessage(delivery, request, code)
    End Function

    Private Shared Function DeliverMessage(ByVal delivery As ITenantEmailDeliveryService, ByVal request As TenantEmailDeliveryRequest, ByRef code As String) As Boolean
        Dim result As EmailDeliveryResult = Nothing
        Try
            result = delivery.Deliver(request)
        Catch ex As Exception
            code = FailureCode(ex)
            Return False
        End Try
        If result Is Nothing Then
            code = "EMAIL_TRANSPORT_RESULT_NULL"
            Return False
        End If
        code = result.Code
        Return result.Status = EmailTransportOperationStatus.Succeeded
    End Function

    Private Shared Function IsMailbox(ByVal value As String) As Boolean
        Dim parsed As MimeKit.MailboxAddress = Nothing
        Return value.IndexOf("@"c) > 0 AndAlso MimeKit.MailboxAddress.TryParse(value, parsed) AndAlso String.Equals(parsed.Address, value, StringComparison.Ordinal)
    End Function

    Private Shared Function NewToken() As String
        Dim bytes(TokenBytesLength - 1) As Byte
        Using rng As New RNGCryptoServiceProvider()
            rng.GetBytes(bytes)
        End Using
        Return Convert.ToBase64String(bytes).TrimEnd("="c).Replace("+"c, "-"c).Replace("/"c, "_"c)
    End Function

    Public Shared Function Sha256Hex(ByVal value As String) As String
        Using sha As SHA256 = SHA256.Create()
            Dim builder As New StringBuilder(64)
            For Each item As Byte In sha.ComputeHash(Encoding.UTF8.GetBytes(value))
                builder.Append(item.ToString("x2", CultureInfo.InvariantCulture))
            Next
            Return builder.ToString()
        End Using
    End Function

    Private Shared Function ToInt(ByVal value As Object) As Integer
        If value Is Nothing OrElse value Is DBNull.Value Then Return 0
        Return Convert.ToInt32(value, CultureInfo.InvariantCulture)
    End Function

    Private Shared Function FailureCode(ByVal ex As Exception) As String
        Dim mysqlError As MySqlException = TryCast(ex, MySqlException)
        If mysqlError IsNot Nothing Then Return mysqlError.Number.ToString(CultureInfo.InvariantCulture)
        Return ex.GetType().Name
    End Function

    Private Shared Function Finish(ByVal result As String, ByVal code As String) As String
        Log(result, code)
        Return result
    End Function

    Private Shared Sub Log(ByVal result As String, ByVal code As String)
        Try
            KeepStoreLog.Info(LogArea, "result=" & result & " code=" & Regex.Replace(Convert.ToString(code), "[^A-Za-z0-9_.-]", "_"))
        Catch
        End Try
    End Sub
End Class
