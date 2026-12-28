Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Reflection
Imports System.Text.RegularExpressions
Imports System.Threading
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-AccessInvite.ps1 (UTENTI-INVITO-ACCESSO-1A), parte LAB: esegue i servizi REALI KeepStoreAccessInvite, PasswordResetTokenIssuance e
' PasswordResetTokenService sul database LAB, con un invio FINTO in memoria al posto della posta. Clienti e accessi sintetici (@example.invalid), cancellati alla
' fine con i loro codici. Verifica l'identita del LAB prima di tutto; utente e segreto arrivano dall'ambiente del processo. Solo ASCII.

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

Public NotInheritable Class FakeDelivery
    Implements ITenantEmailDeliveryService
    Public ReadOnly Requests As New List(Of TenantEmailDeliveryRequest)()
    Public Mode As String = "ok"
    Public During As Action = Nothing
    Public Function Deliver(ByVal request As TenantEmailDeliveryRequest) As EmailDeliveryResult Implements ITenantEmailDeliveryService.Deliver
        SyncLock Requests
            Requests.Add(request)
        End SyncLock
        If During IsNot Nothing Then During()
        If Mode = "throw" Then Throw New InvalidOperationException("finto")
        If Mode = "null" Then Return Nothing
        Dim r As New EmailDeliveryResult()
        r.Status = If(Mode = "ok", EmailTransportOperationStatus.Succeeded, EmailTransportOperationStatus.Failed)
        r.Code = If(Mode = "ok", "FAKE_OK", "FAKE_SMTP_DOWN")
        Return r
    End Function
End Class

Module AccessInviteLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private Const SiteBase As String = "https://www.negozio.example"
    Private failed As Integer = 0
    Private total As Integer = 0
    Private cs As String = ""
    Private tag As String = ""
    Private db As MySqlConnection
    Private ReadOnly Customers As New List(Of Integer)()
    Private ReadOnly Logins As New List(Of Integer)()
    Private ReadOnly Secrets As New List(Of String)()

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
        Exec("INSERT INTO utenti (AziendeId, UtentiTipoId, RagioneSociale, CognomeNome, Email, Abilitato, Listino) VALUES (" & companyId & ", 1, 'KSI" & n & "', 'Prova invito', 'ks.invito." & n & "@example.invalid', 1, 1)")
        Dim id As Integer = Integer.Parse(Scalar("SELECT LAST_INSERT_ID()"))
        Customers.Add(id)
        Return id
    End Function

    Private Function NewLogin(ByVal customerId As Integer, ByVal userName As String) As Integer
        Dim mail As String = "ks.invito.l" & tag & (Logins.Count + 1).ToString() & "@example.invalid"
        Exec("INSERT INTO login (UtentiId, UserName, Password, email, CognomeNome, Abilitato) VALUES (" & customerId & ", '" & userName & "', 'Vecchia-" & tag & "', '" & mail & "', 'Prova Invito', 1)")
        Dim id As Integer = Integer.Parse(Scalar("SELECT LAST_INSERT_ID()"))
        Logins.Add(id)
        Return id
    End Function

    Private Function MailOf(ByVal loginId As Integer) As String
        Return Scalar("SELECT COALESCE(email, '') FROM login WHERE id = " & loginId)
    End Function

    ' Quello che fa il gestionale: biglietto annullato alla nascita, 5 minuti.
    Private Function NewTicket(ByVal loginId As Integer, Optional ByVal origin As String = "gestionale_richiesta", Optional ByVal minutes As Integer = 5) As String
        Dim ticket As String = (Guid.NewGuid().ToString("N") & Guid.NewGuid().ToString("N")).Substring(0, 43)
        Secrets.Add(ticket)
        Exec("INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, UsedAt, RevokedAt, CreatedBy) VALUES (" & loginId & ", SHA2('" & ticket & "', 256), NOW(), DATE_ADD(NOW(), INTERVAL " & minutes & " MINUTE), NULL, NOW(), '" & origin & "')")
        Return ticket
    End Function

    Private Function SendWith(ByVal delivery As FakeDelivery, ByVal companyId As Integer, ByVal ticket As String, ByVal recipient As String) As String
        Dim brand As New KeepStoreEmailBrandInfo()
        brand.CompanyName = "Negozio di prova"
        brand.SiteUrl = SiteBase
        Using connection As MySqlConnection = Open()
            Return KeepStoreAccessInvite.Send(connection, companyId, ticket, KeepStoreAccessInvite.RecipientHash(recipient), SiteBase, brand, delivery)
        End Using
    End Function

    Private Function Codes(ByVal loginId As Integer, ByVal where As String) As Integer
        Return Integer.Parse(Scalar("SELECT COUNT(*) FROM login_password_reset_tokens WHERE LoginId = " & loginId & " AND CreatedBy <> 'gestionale_richiesta' AND " & where))
    End Function

    Private Function TokenIn(ByVal request As TenantEmailDeliveryRequest) As String
        Dim m As Match = Regex.Match(request.PlainTextBody, Regex.Escape(SiteBase & "/resetpassword.aspx?token=") & "([A-Za-z0-9_-]{43})(?![A-Za-z0-9_-])")
        If m.Success Then Secrets.Add(m.Groups(1).Value)
        Return m.Groups(1).Value
    End Function

    Private Function Valid(ByVal token As String) As String
        Dim info As PasswordResetTokenInfo = Nothing
        If Not PasswordResetTokenService.TryValidateToken(token, info) Then Return "no"
        Return If(info.IsInvite, "invito", "recupero") & ":" & info.LoginId.ToString()
    End Function

    ' Un rifiuto: stesso esito, nessuna e-mail, nessun codice nato, biglietto consumato.
    Private Sub Refused(ByVal name As String, ByVal expected As String, ByVal companyId As Integer, ByVal loginId As Integer, ByVal recipient As String)
        Dim before As Integer = Codes(loginId, "1=1")
        Dim post As New FakeDelivery()
        Dim ticket As String = NewTicket(loginId)
        Dim r As String = SendWith(post, companyId, ticket, recipient)
        Check(r = expected AndAlso post.Requests.Count = 0 AndAlso Codes(loginId, "1=1") = before AndAlso
              Scalar("SELECT UsedAt IS NOT NULL FROM login_password_reset_tokens WHERE TokenHash = SHA2('" & ticket & "', 256)") = "1", name & " (" & r & ")")
    End Sub

    Private Sub InjectConnectionString()
        ' La stringa entra nella configurazione solo in memoria: nessun segreto in un file.
        Dim settings As ConnectionStringSettingsCollection = ConfigurationManager.ConnectionStrings
        GetType(ConfigurationElementCollection).GetField("bReadOnly", BindingFlags.Instance Or BindingFlags.NonPublic).SetValue(settings, False)
        settings.Add(New ConnectionStringSettings("EntropicConnectionString", cs))
    End Sub

    ' SITE-SIGNUP-NOTICES-1A: avviso al cliente approvato. Il biglietto ha un'impronta sua e non tocca mai un invito vivo.
    Private Function NewApproval(ByVal loginId As Integer, Optional ByVal origin As String = "gestionale_avviso", Optional ByVal minutes As Integer = 5, Optional ByVal revoked As String = "NOW()") As String
        Dim ticket As String = (Guid.NewGuid().ToString("N") & Guid.NewGuid().ToString("N")).Substring(0, 43)
        Secrets.Add(ticket)
        Exec("INSERT INTO login_password_reset_tokens (LoginId, TokenHash, CreatedAt, ExpiresAt, UsedAt, RevokedAt, CreatedBy) VALUES (" & loginId & ", SHA2('avviso:" & ticket & "', 256), NOW(), DATE_ADD(NOW(), INTERVAL " & minutes & " MINUTE), NULL, " & revoked & ", '" & origin & "')")
        Return ticket
    End Function

    Private Function Approve(ByVal delivery As FakeDelivery, ByVal companyId As Integer, ByVal ticket As String, ByVal recipient As String) As String
        Dim brand As New KeepStoreEmailBrandInfo()
        brand.CompanyName = "Negozio di prova"
        brand.SiteUrl = SiteBase
        Using connection As MySqlConnection = Open()
            Return KeepStoreAccessInvite.SendApproval(connection, companyId, ticket, KeepStoreAccessInvite.RecipientHash(recipient), SiteBase, brand, delivery)
        End Using
    End Function

    Private Function StateOf(ByVal ticket As String) As String
        Return Scalar("SELECT CONCAT(CreatedBy, '/', UsedAt IS NOT NULL, '/', RevokedAt IS NOT NULL) FROM login_password_reset_tokens WHERE TokenHash = SHA2('avviso:" & ticket & "', 256)")
    End Function

    Private Sub Approvals(ByVal a As Integer, ByVal b As Integer, ByVal customerId As Integer, ByVal loginId As Integer, ByVal mail As String, ByVal invite As String)
        Dim t0 As String = Nothing, h0 As String = Nothing
        Dim body As String = "=" & New String("a"c, 43) & "&destinatario=" & New String("0"c, 64)
        Check(KeepStoreAccessInvite.TryParseApprovalBody("avviso" & body, t0, h0) AndAlso Not KeepStoreAccessInvite.TryParseApprovalBody("biglietto" & body, t0, h0) AndAlso Not KeepStoreAccessInvite.TryParseBody("avviso" & body, t0, h0), "A0 i due corpi non si confondono")
        Dim original As String = Scalar("SELECT CanOrder FROM utenti WHERE Id = " & customerId)
        Exec("UPDATE utenti SET CanOrder = 0 WHERE Id = " & customerId)
        Dim post As New FakeDelivery()
        Dim early As String = NewApproval(loginId)
        Check(Approve(post, a, early, mail) = "non_approvato" AndAlso post.Requests.Count = 0 AndAlso StateOf(early) = "gestionale_avviso/1/1", "A1 cliente non ancora approvato: niente e-mail")
        Exec("UPDATE utenti SET CanOrder = 1 WHERE Id = " & customerId)
        Dim codesBefore As Integer = Codes(loginId, "CreatedBy IN ('web_remind', 'gestionale_invito', 'gestionale_inviato')")
        Dim good As String = NewApproval(loginId)
        Check(Valid(good) = "no" AndAlso SendWith(post, a, good, mail) = "non_valido" AndAlso post.Requests.Count = 0, "A2 il biglietto dell'avviso non e un codice e non fa partire un invito")
        Check(Approve(post, a, NewTicket(loginId), mail) = "non_valido" AndAlso post.Requests.Count = 0, "A3 il biglietto dell'invito non fa partire l'avviso")
        Check(Approve(post, b, good, mail) = "non_valido" AndAlso StateOf(good) = "gestionale_avviso/0/1", "A4 un'altra azienda non lo consuma")
        Check(Approve(post, a, good, " " & mail.ToUpperInvariant()) = "spedito" AndAlso post.Requests.Count = 1 AndAlso StateOf(good) = "gestionale_avvisato/1/1", "A5 spedito e segnato")
        If post.Requests.Count = 1 Then
            Dim q As TenantEmailDeliveryRequest = post.Requests(0)
            Check(q.AziendaId = a AndAlso q.Classification = "ACCOUNT_APPROVED" AndAlso q.ToRecipients.Count = 1 AndAlso q.ToRecipients(0).Address = mail AndAlso q.BccRecipients.Count = 0 AndAlso
                  q.PlainTextBody.Contains(SiteBase & "/login.aspx") AndAlso q.PlainTextBody.IndexOf("token", StringComparison.OrdinalIgnoreCase) < 0 AndAlso q.PlainTextBody.Contains("puoi ordinare"), "A6 messaggio e destinatario")
        End If
        Check(Approve(post, a, good, mail) = "non_valido" AndAlso post.Requests.Count = 1, "A7 una volta sola")
        Check(Valid(invite) = "invito:" & loginId AndAlso Codes(loginId, "CreatedBy IN ('web_remind', 'gestionale_invito', 'gestionale_inviato')") = codesBefore, "A8 l'invito vivo resta vivo e nessun codice nasce")
        Dim bad As New FakeDelivery()
        Check(Approve(bad, a, NewApproval(loginId, minutes:=-1), mail) = "non_valido" AndAlso Approve(bad, a, NewApproval(loginId, "gestionale_avvisato"), mail) = "non_valido" AndAlso
              Approve(bad, a, NewApproval(loginId, revoked:="NULL"), mail) = "non_valido" AndAlso Approve(bad, a, NewApproval(loginId), "altro." & mail) = "email_cambiata" AndAlso bad.Requests.Count = 0, "A9 scaduto, gia spedito, non annullato, altro indirizzo")
        Exec("DELETE FROM login_password_reset_tokens WHERE LoginId = " & loginId & " AND CreatedBy = 'gestionale_avviso' AND RevokedAt IS NULL")
        Exec("UPDATE login SET Abilitato = 0 WHERE id = " & loginId)
        Check(Approve(bad, a, NewApproval(loginId), mail) = "accesso_spento" AndAlso bad.Requests.Count = 0, "A10 accesso spento")
        Exec("UPDATE login SET Abilitato = 1 WHERE id = " & loginId)
        bad.Mode = "fail"
        Dim down As String = NewApproval(loginId)
        Check(Approve(bad, a, down, mail) = "posta_non_partita" AndAlso StateOf(down) = "gestionale_avviso/1/1", "A11 posta ferma: non segnato come spedito")
        Exec("UPDATE utenti SET CanOrder = " & If(original = "", "NULL", original) & " WHERE Id = " & customerId)
        Exec("DELETE FROM login_password_reset_tokens WHERE LoginId = " & loginId & " AND CreatedBy IN ('gestionale_avviso', 'gestionale_avvisato')")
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

        ' B0 corpo della richiesta
        Dim t0 As String = Nothing, h0 As String = Nothing
        Dim sample As String = New String("a"c, 43), sampleHash As String = New String("0"c, 64)
        Check(KeepStoreAccessInvite.TryParseBody("biglietto=" & sample & "&destinatario=" & sampleHash, t0, h0) AndAlso t0 = sample AndAlso h0 = sampleHash, "B0 corpo giusto")
        Check(Not KeepStoreAccessInvite.TryParseBody("", t0, h0) AndAlso Not KeepStoreAccessInvite.TryParseBody(Nothing, t0, h0) AndAlso
              Not KeepStoreAccessInvite.TryParseBody("biglietto=" & sample & "&destinatario=" & sampleHash & vbLf, t0, h0) AndAlso
              Not KeepStoreAccessInvite.TryParseBody("biglietto=" & sample & "x&destinatario=" & sampleHash, t0, h0) AndAlso
              Not KeepStoreAccessInvite.TryParseBody("biglietto=" & sample, t0, h0), "B0 corpi sbagliati rifiutati")

        ' I1 invito riuscito
        Dim c1 As Integer = NewCustomer(a)
        Dim l1 As Integer = NewLogin(c1, "ksinv" & tag & "a")
        Exec("INSERT INTO utentiindirizzi (UtenteId, RagioneSocialeA) VALUES (" & c1 & ", 'Uno'), (" & c1 & ", 'Due')")
        Dim ticket1 As String = NewTicket(l1)
        Check(Valid(ticket1) = "no", "I0 il biglietto non apre la pagina della password")
        Dim m0 As String = ""
        Check(Not PasswordResetTokenService.CompleteReset(ticket1, "Nuova-123456", "Nuova-123456", m0) AndAlso Scalar("SELECT Password FROM login WHERE id = " & l1) = "Vecchia-" & tag, "I0 il biglietto non cambia la password")
        Dim ok As New FakeDelivery()
        Dim during As String = ""
        ok.During = Sub()
                        Using other As MySqlConnection = Open(), cmd As New MySqlCommand("SELECT CONCAT(CreatedBy, '/', TIMESTAMPDIFF(HOUR, CreatedAt, ExpiresAt)) FROM login_password_reset_tokens WHERE LoginId = " & l1 & " AND CreatedBy <> 'gestionale_richiesta'", other)
                            during = Convert.ToString(cmd.ExecuteScalar())
                        End Using
                    End Sub
        Dim r As String = SendWith(ok, a, ticket1, "  " & MailOf(l1).ToUpperInvariant() & " ")
        Check(r = "spedito" AndAlso ok.Requests.Count = 1, "I1 spedito, una e-mail (" & r & ")")
        Check(during = "gestionale_invito/72", "I1 durante la spedizione il codice e gia un invito di 3 giorni (" & during & ")")
        Dim token1 As String = ""
        If ok.Requests.Count = 1 Then
            Dim q As TenantEmailDeliveryRequest = ok.Requests(0)
            token1 = TokenIn(q)
            Check(q.AziendaId = a AndAlso q.ToRecipients.Count = 1 AndAlso q.ToRecipients(0).Address = MailOf(l1) AndAlso q.CcRecipients.Count = 0 AndAlso q.BccRecipients.Count = 0, "I1 un solo destinatario, nessuna copia")
            Check(q.Classification = "ACCOUNT_INVITE" AndAlso q.Subject.Contains("Negozio di prova"), "I1 classificazione propria e oggetto")
            Check(q.PlainTextBody.Contains("ksinv" & tag & "a") AndAlso q.HtmlBody.Contains("ksinv" & tag & "a") AndAlso q.HtmlBody.Contains(token1) AndAlso q.PlainTextBody.Contains("3 giorni"), "I1 nome utente, link e durata nel testo e nell'HTML")
            Check(Not q.PlainTextBody.Contains("Vecchia-") AndAlso Not q.HtmlBody.Contains("Vecchia-") AndAlso Not q.HtmlBody.Contains(ticket1), "I1 nessuna password e nessun biglietto nel messaggio")
        End If
        Check(token1 <> "" AndAlso Codes(l1, "TokenHash = SHA2('" & token1 & "', 256) AND CreatedBy = 'gestionale_inviato' AND UsedAt IS NULL AND RevokedAt IS NULL AND TIMESTAMPDIFF(HOUR, CreatedAt, ExpiresAt) = 72") = 1, "I1 codice vivo, segnato come inviato, 3 giorni")
        Check(Valid(token1) = "invito:" & l1, "I1 la pagina riconosce l'invito")

        ' I2 stesso biglietto di nuovo; I3 due insieme
        Dim again As New FakeDelivery()
        Check(SendWith(again, a, ticket1, MailOf(l1)) = "non_valido" AndAlso again.Requests.Count = 0 AndAlso Valid(token1) = "invito:" & l1, "I2 biglietto gia usato: rifiutato, il primo invito resta valido")
        Dim ticket3 As String = NewTicket(l1)
        Dim both As New FakeDelivery()
        Dim results(3) As String
        Dim threads(3) As Thread
        Dim mail1 As String = MailOf(l1)
        For i As Integer = 0 To 3
            Dim k As Integer = i
            threads(i) = New Thread(Sub() results(k) = SendWith(both, a, ticket3, mail1))
            threads(i).Start()
        Next
        For Each th As Thread In threads
            th.Join()
        Next
        Array.Sort(results)
        Check(String.Join(",", results) = "non_valido,non_valido,non_valido,spedito" AndAlso both.Requests.Count = 1, "I3 stesso biglietto quattro volte insieme: una sola e-mail (" & String.Join(",", results) & ")")
        Dim token3 As String = If(both.Requests.Count = 0, "", TokenIn(both.Requests(0)))
        Check(Valid(token1) = "no" AndAlso Valid(token3) = "invito:" & l1, "I4 un invito nuovo annulla quello di prima")

        ' I5 biglietti non buoni
        Dim bad As New FakeDelivery()
        Check(SendWith(bad, a, NewTicket(l1, minutes:=-1), mail1) = "non_valido" AndAlso SendWith(bad, a, NewTicket(l1, "web_remind"), mail1) = "non_valido" AndAlso
              SendWith(bad, a, NewTicket(l1, "gestionale_inviato"), mail1) = "non_valido" AndAlso SendWith(bad, a, sample, mail1) = "non_valido" AndAlso
              SendWith(bad, a, token3, mail1) = "non_valido" AndAlso bad.Requests.Count = 0 AndAlso Valid(token3) = "invito:" & l1, "I5 biglietto scaduto, di altra origine o inventato, o un codice vero: rifiutati")
        Refused("I6 cliente di un'altra azienda", "non_valido", b, l1, mail1)

        Approvals(a, b, c1, l1, mail1, token3)

        ' R condizioni, ognuna rimessa a posto
        Exec("UPDATE login SET Abilitato = 0 WHERE id = " & l1)
        Refused("R1 accesso spento", "accesso_spento", a, l1, mail1)
        Check(Valid(token3) = "no", "R1 accesso spento: il link gia spedito non apre la pagina")
        Dim m1 As String = ""
        Check(Not PasswordResetTokenService.CompleteReset(token3, "Nuova-123456", "Nuova-123456", m1) AndAlso m1.Contains("link di reset"), "R1 accesso spento: il link non cambia la password")
        Exec("UPDATE login SET Abilitato = 1 WHERE id = " & l1)
        Exec("UPDATE utenti SET Abilitato = 0 WHERE Id = " & c1)
        Refused("R2 cliente disabilitato", "accesso_spento", a, l1, mail1)
        Check(Valid(token3) = "no" AndAlso Not PasswordResetTokenService.CompleteReset(token3, "Nuova-123456", "Nuova-123456", m1), "R2 cliente disabilitato: il link non funziona")
        Exec("UPDATE utenti SET Abilitato = 1, Listino = 0 WHERE Id = " & c1)
        Refused("R3 listino mancante", "senza_listino", a, l1, mail1)
        Exec("UPDATE utenti SET Listino = 1 WHERE Id = " & c1)
        Refused("R4 indirizzo diverso da quello confermato", "email_cambiata", a, l1, "altro." & mail1)
        For Each wrong As String In New String() {"", "   ", "senza chiocciola", "Nome <a@example.invalid>"}
            Exec("UPDATE login SET email = '" & wrong & "' WHERE id = " & l1)
            Refused("R5 e-mail mancante o non valida", "email_mancante", a, l1, wrong)
        Next
        Exec("UPDATE login SET email = '" & mail1 & "' WHERE id = " & l1)
        Dim c2 As Integer = NewCustomer(a)
        Dim l2 As Integer = NewLogin(c2, "KSINV" & tag & "A")
        Exec("UPDATE login SET Abilitato = 0 WHERE id = " & l2)
        Refused("R6 nome utente anche su un accesso spento (maiuscole diverse)", "nome_doppio", a, l1, mail1)
        Exec("UPDATE utenti SET AziendeId = " & b & " WHERE Id = " & c2)
        Dim elsewhere As New FakeDelivery()
        Check(SendWith(elsewhere, a, NewTicket(l1), mail1) = "spedito", "R7 stesso nome in un'altra azienda: non conta")
        Exec("UPDATE login SET UtentiId = " & c1 & ", UserName = 'ksinv" & tag & "z' WHERE id = " & l2)
        Refused("R8 cliente con due accessi", "accesso_doppio", a, l1, mail1)
        Exec("DELETE FROM login WHERE id = " & l2)

        ' F spedizione fallita: annullato solo il proprio codice
        For Each mode As String In New String() {"fail", "throw", "null"}
            Dim down As New FakeDelivery()
            down.Mode = mode
            Check(SendWith(down, a, NewTicket(l1), mail1) = "posta_non_partita" AndAlso down.Requests.Count = 1 AndAlso Codes(l1, "UsedAt IS NULL AND RevokedAt IS NULL") = 0 AndAlso
                  Scalar("SELECT CreatedBy FROM login_password_reset_tokens WHERE LoginId = " & l1 & " ORDER BY id DESC LIMIT 1") = "gestionale_invito", "F1 posta non partita (" & mode & "): nessun codice vivo, mai segnato come inviato")
        Next
        Dim newer As String = "n" & Guid.NewGuid().ToString("N") & "0123456789"
        Secrets.Add(newer)
        Dim crossed As New FakeDelivery()
        crossed.Mode = "fail"
        crossed.During = Sub()
                             Using other As MySqlConnection = Open()
                                 PasswordResetTokenIssuance.TryIssue(other, l1, mail1, KeepStoreAccessInvite.Sha256Hex(newer), Nothing, Nothing)
                             End Using
                         End Sub
        Check(SendWith(crossed, a, NewTicket(l1), mail1) = "posta_non_partita" AndAlso Valid(newer) = "recupero:" & l1, "F2 la spedizione fallita non annulla un codice piu recente")
        Check(Codes(l1, "TokenHash = SHA2('" & newer & "', 256) AND CreatedBy = 'web_remind' AND TIMESTAMPDIFF(MINUTE, CreatedAt, ExpiresAt) = 30") = 1, "F3 il recupero di oggi resta di 30 minuti")

        ' P scelta della password
        Dim last As New FakeDelivery()
        Check(SendWith(last, a, NewTicket(l1), mail1) = "spedito", "P0 invito")
        Dim token As String = If(last.Requests.Count = 0, "", TokenIn(last.Requests(0)))
        Dim msg As String = ""
        Check(PasswordResetTokenService.CompleteReset(token, "Nuova-123456", "Nuova-123456", msg) AndAlso Scalar("SELECT Password FROM login WHERE id = " & l1) = "Nuova-123456", "P1 il link cambia la password")
        Check(Not PasswordResetTokenService.CompleteReset(token, "Altra-123456", "Altra-123456", msg) AndAlso Valid(token) = "no", "P2 il link si usa una volta sola")
        Check(Codes(l1, "CreatedBy = 'gestionale_inviato' AND UsedAt IS NOT NULL") = 1, "P3 il gestionale puo leggere quando la password e stata scelta")

        Dim joined As String = String.Join(vbLf, KeepStoreLog.Lines)
        Dim clean As Boolean = KeepStoreLog.Lines.Count > 20 AndAlso Not joined.Contains("@") AndAlso joined.IndexOf("ksinv", StringComparison.OrdinalIgnoreCase) < 0 AndAlso Not joined.Contains("finto")
        For Each secret As String In Secrets
            If joined.Contains(secret) OrElse joined.Contains(KeepStoreAccessInvite.Sha256Hex(secret)) Then clean = False
        Next
        Check(clean, "L1 registro senza indirizzi, nomi utente, codici o impronte")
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
                Check(Scalar("SELECT (SELECT COUNT(*) FROM utenti WHERE RagioneSociale LIKE 'KSI" & tag & "%') + (SELECT COUNT(*) FROM login WHERE UserName LIKE 'ksinv" & tag & "%')") = "0", "Z1 righe di prova cancellate")
                db.Close()
            End Try
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & " " & Regex.Replace(ex.Message, "[\r\n]+", " "))
            Return 2
        End Try
        Console.WriteLine("ACCESS_INVITE_LAB total=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function
End Module
