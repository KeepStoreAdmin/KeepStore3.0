Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports MySql.Data.MySqlClient

' Banco di Tools/Test-SignupNotices.ps1 (SITE-SIGNUP-NOTICES-1A): classi vere del sito, trasporto finto. Nessuna e-mail esce da qui, nessun database.
Public Module KeepStoreLog
    Public ReadOnly Lines As New List(Of String)()
    Public Sub Info(ByVal source As String, ByVal message As String, Optional ByVal context As System.Web.HttpContext = Nothing)
        SyncLock Lines
            Lines.Add(source & " " & message)
        End SyncLock
    End Sub
End Module

Public NotInheritable Class NoticeTransport
    Implements IEmailTransport

    Public ReadOnly Requests As New List(Of EmailTransportRequest)()
    Public ReadOnly Texts As New List(Of String)()
    Public ReadOnly Htmls As New List(Of String)()
    Public Mode As String = "ok"

    Public Function Deliver(ByVal request As EmailTransportRequest) As EmailDeliveryResult Implements IEmailTransport.Deliver
        Requests.Add(request)
        Htmls.Add(request.Message.HtmlBody)
        Texts.Add(request.Message.Subject & vbLf & "TO=" & request.Message.To.ToString() & vbLf & "REPLY=" & request.Message.ReplyTo.ToString() & vbLf & request.Message.HtmlBody & vbLf & request.Message.TextBody)
        If Mode = "throw" Then Throw New InvalidOperationException("mario@cliente.example.it")
        If Mode = "null" Then Return Nothing
        Return New EmailDeliveryResult() With {.Status = If(Mode = "ok", EmailTransportOperationStatus.Succeeded, EmailTransportOperationStatus.Failed), .Code = "X"}
    End Function

    Public Function VerifyConnection(ByVal connectionString As String, ByVal aziendaId As Integer, ByVal purpose As String,
                                     ByVal correlationId As String) As EmailConnectionVerificationResult Implements IEmailTransport.VerifyConnection
        Return Nothing
    End Function
End Class

Public Module SignupNoticesHarness
    Private _checks As Integer
    Private _failures As Integer
    Private ReadOnly Now0 As New DateTime(2026, 12, 28, 10, 0, 0, DateTimeKind.Utc)

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        _checks += 1
        If condition Then Return
        _failures += 1
        Console.WriteLine("FAIL " & code)
    End Sub

    Private Function Brand() As KeepStoreEmailBrandInfo
        Return New KeepStoreEmailBrandInfo() With {.CompanyName = "Alfa", .SupportEmail = "info@alfa.example.it", .SiteUrl = "https://alfa.example.it/", .LogoWeb = "alfa.png"}
    End Function

    Private Function Person(ByVal kind As RegistrationCustomerType, ByVal canOrder As Integer) As KeepStoreSignupInfo
        Return New KeepStoreSignupInfo() With {.CustomerType = kind, .CanOrder = canOrder, .Name = "Rossi Mario", .VatNumber = "01234567890", .City = "Napoli (NA)",
                                               .Phone = "081 000000", .Email = "mario@cliente.example.it"}
    End Function

    Private Function SendNow(ByVal transport As NoticeTransport, ByVal choice As Integer, ByVal target As String, ByVal info As KeepStoreSignupInfo,
                             Optional ByVal limiter As KeepStoreSignupNoticeLimiter = Nothing, Optional ByVal company As Integer = 1, Optional ByVal at As DateTime = Nothing) As Boolean
        Return KeepStoreSignupNotice.Send(New TenantEmailDeliveryService(transport, "db"), If(limiter, New KeepStoreSignupNoticeLimiter()), company,
                                          New KeepStoreSignupNoticeSettings() With {.Choice = choice, .Address = target}, Brand(), info, If(at = Nothing, Now0, at))
    End Function

    Private Function Database(ByVal mode As String, ByVal connection As String) As Integer
        Using c As New MySqlConnection(connection)
            c.Open()
            Dim settings As KeepStoreSignupNoticeSettings = KeepStoreSignupNotice.Load(c, 1)
            If mode = "vecchio" Then
                Check(settings Is Nothing, "D1_OLD_DATABASE_IS_NO_NOTICE")
            Else
                Check(settings IsNot Nothing AndAlso settings.Choice = 2 AndAlso settings.Address = "vendite@alfa.example.it", "D2_SETTINGS")
                Dim other As KeepStoreSignupNoticeSettings = KeepStoreSignupNotice.Load(c, 2)
                Check(other IsNot Nothing AndAlso other.Choice = 0 AndAlso other.Address = "", "D3_NOT_CHOSEN")
                Check(KeepStoreSignupNotice.Load(c, 3) Is Nothing, "D4_NO_ROW")
            End If
            Using tx As MySqlTransaction = c.BeginTransaction()
                Dim account As KeepStoreSecurityRecipient = KeepStoreAccountSecurityNotice.ReadRecipient(c, tx, 100)
                Check(account IsNot Nothing AndAlso account.CompanyId = 7 AndAlso account.Address = "mario@cliente.example.it", "D5_RECIPIENT")
                Check(KeepStoreAccountSecurityNotice.ReadRecipient(c, tx, 101) Is Nothing AndAlso KeepStoreAccountSecurityNotice.ReadRecipient(c, tx, 999) Is Nothing, "D6_NO_ADDRESS")
                tx.Rollback()
            End Using
        End Using
        Console.WriteLine("SIGNUP_NOTICES_HARNESS checks=" & _checks.ToString() & " failures=" & _failures.ToString())
        Return If(_failures = 0, 0, 1)
    End Function

    Public Function Main(ByVal args As String()) As Integer
        If args.Length = 2 Then Return Database(args(0), args(1))
        ' S: chi fa partire l'avviso. Riga = scelta, colonne = privato ok, privato da approvare, azienda ok, azienda da approvare, ente ok, ente da approvare
        Dim expected As String() = {"000000", "010101", "001111", "111111"}
        For choice As Integer = 0 To 3
            Dim got As String = ""
            For Each kind As RegistrationCustomerType In New RegistrationCustomerType() {RegistrationCustomerType.PrivateCustomer, RegistrationCustomerType.Company, RegistrationCustomerType.PublicBody}
                For canOrder As Integer = 1 To 0 Step -1
                    Dim t As New NoticeTransport()
                    Dim sent As Boolean = SendNow(t, choice, "", Person(kind, canOrder))
                    got &= If(sent AndAlso t.Requests.Count = 1, "1", If(Not sent AndAlso t.Requests.Count = 0, "0", "X"))
                Next
            Next
            Check(got = expected(choice), "S" & choice.ToString() & " " & got)
        Next
        Dim privateWithVat As New NoticeTransport()
        Check(Not SendNow(privateWithVat, 2, "", Person(RegistrationCustomerType.PrivateCustomer, 1)), "S5_PRIVATE_WITH_VAT_IS_NOT_A_COMPANY")
        Check(Not SendNow(New NoticeTransport(), 9, "", Person(RegistrationCustomerType.Company, 0)), "S6_UNKNOWN_CHOICE_IS_NOTHING")

        ' T: destinatario, risposta, testo
        Dim shop As New NoticeTransport()
        Check(SendNow(shop, 3, "", Person(RegistrationCustomerType.Company, 0)), "T1_SENT")
        Check(shop.Requests(0).PrimaryRecipientFromProfileReplyTo AndAlso shop.Requests(0).Message.To.Count = 0 AndAlso Not shop.Requests(0).AdministrativeCopyFromProfileReplyTo, "T2_SHOP_MAILBOX")
        Check(shop.Requests(0).Classification = "ADMINISTRATIVE_NOTIFICATION" AndAlso shop.Requests(0).Message.Subject = "Nuova iscrizione da approvare", "T3_SUBJECT_TO_APPROVE")
        Check(shop.Texts(0).Contains("REPLY=mario@cliente.example.it"), "T4_REPLY_TO_CUSTOMER")
        Check(shop.Texts(0).Contains("Rossi Mario") AndAlso shop.Texts(0).Contains("01234567890") AndAlso shop.Texts(0).Contains("Napoli (NA)") AndAlso shop.Texts(0).Contains("081 000000") AndAlso
              shop.Texts(0).Contains("Azienda") AndAlso shop.Texts(0).Contains("Pannello del sito"), "T5_CONTENT")
        Dim own As New NoticeTransport()
        Check(SendNow(own, 3, " vendite@alfa.example.it ", Person(RegistrationCustomerType.PrivateCustomer, 1)) AndAlso own.Requests(0).Message.To.ToString().Contains("vendite@alfa.example.it") AndAlso
              Not own.Requests(0).PrimaryRecipientFromProfileReplyTo AndAlso own.Requests(0).Message.Subject = "Nuova iscrizione al sito" AndAlso Not own.Texts(0).Contains("da approvare"), "T6_OWN_ADDRESS_AND_ACTIVE_CUSTOMER")
        Dim evil As KeepStoreSignupInfo = Person(RegistrationCustomerType.Company, 0)
        evil.Name = "Mario" & vbCrLf & "Bcc: x@example.it" & ChrW(&H202E) & "<b>ciao</b>" & New String("z"c, 400)
        Dim odd As New NoticeTransport()
        Check(SendNow(odd, 3, "", evil) AndAlso odd.Requests.Count = 1, "T7_ODD_NAME_IS_SENT")
        Check(odd.Htmls(0).Contains("&lt;b&gt;ciao") AndAlso Not odd.Htmls(0).Contains("<b>ciao") AndAlso Not odd.Texts(0).Contains(ChrW(&H202E)) AndAlso
              Not odd.Texts(0).Contains(New String("z"c, 150)) AndAlso odd.Htmls(0).Contains("Mario Bcc: x@example.it") AndAlso odd.Requests(0).Message.Bcc.Count = 0, "T8_ODD_NAME_IS_HARMLESS")

        ' F: ogni mancata spedizione risponde falso, cosi la conferma del cliente porta ancora la copia al negozio
        For Each mode As String In New String() {"fail", "null", "throw"}
            Dim broken As New NoticeTransport() With {.Mode = mode}
            Check(Not SendNow(broken, 3, "", Person(RegistrationCustomerType.Company, 0)) AndAlso broken.Requests.Count = 1, "F1_" & mode)
        Next
        Check(Not SendNow(New NoticeTransport(), 3, "non-valida", Person(RegistrationCustomerType.Company, 0)), "F2_BAD_ADDRESS")
        Check(Not SendNow(New NoticeTransport(), 3, "", Person(RegistrationCustomerType.Company, 0), company:=0), "F3_NO_COMPANY")
        Check(Not KeepStoreSignupNotice.Send(New TenantEmailDeliveryService(New NoticeTransport(), "db"), New KeepStoreSignupNoticeLimiter(), 1, Nothing, Brand(), Person(RegistrationCustomerType.Company, 0), Now0), "F4_NO_SETTINGS")

        ' L: tetto per azienda in un'ora
        Dim limiter As New KeepStoreSignupNoticeLimiter()
        Dim many As New NoticeTransport()
        Dim sentCount As Integer = 0
        For i As Integer = 1 To 40
            If SendNow(many, 3, "", Person(RegistrationCustomerType.Company, 0), limiter, 1, Now0.AddMinutes(i)) Then sentCount += 1
        Next
        Check(sentCount = 30 AndAlso many.Requests.Count = 30, "L1_THIRTY_AN_HOUR " & sentCount.ToString())
        Check(SendNow(New NoticeTransport(), 3, "", Person(RegistrationCustomerType.Company, 0), limiter, 2, Now0.AddMinutes(40)), "L2_ANOTHER_COMPANY")
        Check(SendNow(New NoticeTransport(), 3, "", Person(RegistrationCustomerType.Company, 0), limiter, 1, Now0.AddMinutes(62)), "L3_AFTER_AN_HOUR")

        ' C: copia nascosta della conferma al cliente
        For Each skip As Boolean In New Boolean() {False, True}
            Dim t As New NoticeTransport()
            Dim r As New TenantEmailDeliveryRequest() With {.AziendaId = 1, .Classification = TenantEmailMessageClassifications.AccountRegistration, .Subject = "Registrazione account Alfa", .PlainTextBody = "x", .SkipAdministrativeCopy = skip}
            r.ToRecipients.Add(New TenantEmailRecipient() With {.Address = "mario@cliente.example.it"})
            Check(New TenantEmailDeliveryService(t, "db").Deliver(r).Status = EmailTransportOperationStatus.Succeeded AndAlso t.Requests(0).AdministrativeCopyFromProfileReplyTo = Not skip, "C1_COPY_SKIP_" & skip.ToString())
        Next
        Dim noTo As New TenantEmailDeliveryRequest() With {.AziendaId = 1, .Classification = TenantEmailMessageClassifications.PasswordReset, .Subject = "x", .PlainTextBody = "x"}
        Check(New TenantEmailDeliveryService(New NoticeTransport(), "db").Deliver(noTo).Code = "EMAIL_TO_INVALID", "C2_OTHERS_STILL_NEED_A_RECIPIENT")

        ' P: avvisi di sicurezza al cliente
        Dim security As New NoticeTransport()
        Dim queued As New List(Of Action)()
        Dim account As New KeepStoreSecurityRecipient() With {.CompanyId = 1, .Address = "vecchia@cliente.example.it"}
        Dim outcome As String = KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(security, "db"), Sub(work As Action) queued.Add(work), 1, Brand(), account, KeepStoreAccountSecurityNotice.PasswordChange, New DateTime(2026, 12, 28, 11, 5, 0))
        Check(outcome = "QUEUED" AndAlso queued.Count = 1 AndAlso security.Requests.Count = 0, "P1_QUEUED_NOT_WAITED")
        queued(0)()
        Check(security.Requests.Count = 1 AndAlso security.Texts(0).Contains("TO=vecchia@cliente.example.it") AndAlso Not security.Requests(0).AdministrativeCopyFromProfileReplyTo, "P2_ONLY_THE_CUSTOMER")
        Check(security.Texts(0).Contains("28/12/2026 alle 11:05") AndAlso security.Texts(0).Contains("Non sei stato tu") AndAlso security.Texts(0).IndexOf("token", StringComparison.OrdinalIgnoreCase) < 0, "P3_CONTENT")
        Dim mail As New NoticeTransport()
        KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(mail, "db"), Sub(work As Action) work(), 1, Brand(), account, KeepStoreAccountSecurityNotice.EmailChange, New DateTime(2026, 12, 28, 11, 5, 0))
        Check(mail.Requests.Count = 1 AndAlso mail.Texts(0).Contains("indirizzo e-mail del tuo account"), "P4_EMAIL_CHANGE")
        Dim none As New NoticeTransport()
        Check(KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(none, "db"), Sub(work As Action) work(), 2, Brand(), account, KeepStoreAccountSecurityNotice.PasswordChange, Now0) = "INVALID" AndAlso none.Requests.Count = 0, "P5_OTHER_COMPANY")
        Check(KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(none, "db"), Sub(work As Action) work(), 1, Brand(), Nothing, KeepStoreAccountSecurityNotice.PasswordChange, Now0) = "INVALID", "P6_NO_ACCOUNT")
        account.Address = " "
        Check(KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(none, "db"), Sub(work As Action) work(), 1, Brand(), account, KeepStoreAccountSecurityNotice.PasswordChange, Now0) = "INVALID", "P7_NO_ADDRESS")
        account.Address = "vecchia@cliente.example.it"
        Check(KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(none, "db"), Sub(work As Action) Throw New InvalidOperationException("x"), 1, Brand(), account, KeepStoreAccountSecurityNotice.PasswordChange, Now0) = "FAILED", "P8_NO_QUEUE")
        none.Mode = "throw"
        KeepStoreAccountSecurityNotice.Send(New TenantEmailDeliveryService(none, "db"), Sub(work As Action) work(), 1, Brand(), account, KeepStoreAccountSecurityNotice.PasswordChange, Now0)

        Dim joined As String = String.Join(vbLf, KeepStoreLog.Lines)
        Check(KeepStoreLog.Lines.Count > 5 AndAlso Not joined.Contains("@") AndAlso Not joined.Contains("Rossi"), "Z1_LOG_WITHOUT_PERSONAL_DATA")
        Console.WriteLine("SIGNUP_NOTICES_HARNESS checks=" & _checks.ToString() & " failures=" & _failures.ToString())
        Return If(_failures = 0, 0, 1)
    End Function
End Module
