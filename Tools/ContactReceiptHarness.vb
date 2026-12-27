Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Threading

' Banco di Tools/Test-ContactReceipt.ps1: classi vere del sito, trasporto finto. Nessuna e-mail esce da qui.
Public Module KeepStoreLog
    Public ReadOnly Lines As New List(Of String)()
    Public Sub Info(ByVal source As String, ByVal message As String, ByVal context As Object)
        SyncLock Lines
            Lines.Add(source & " " & message)
        End SyncLock
    End Sub
End Module

Public NotInheritable Class ReceiptTransport
    Implements IEmailTransport

    Public ReadOnly Sent As New List(Of String)()
    Public LastBody As String = String.Empty
    Public Mode As String = "ok"

    Public Function Deliver(ByVal request As EmailTransportRequest) As EmailDeliveryResult Implements IEmailTransport.Deliver
        If Mode = "throw" Then Throw New InvalidOperationException("mario@cliente.example.it")
        LastBody = request.Message.Subject & vbLf & request.Message.HtmlBody & vbLf & request.Message.TextBody
        Sent.Add(request.AziendaId.ToString() & "|" & request.Classification & "|to=" & request.Message.To.ToString() &
                 "|cc=" & request.Message.Cc.Count.ToString() & "|bcc=" & request.Message.Bcc.Count.ToString() & "|reply=" & request.Message.ReplyTo.Count.ToString() &
                 "|admin=" & request.AdministrativeCopyFromProfileReplyTo.ToString() & "|shop=" & request.PrimaryRecipientFromProfileReplyTo.ToString())
        If Mode = "null" Then Return Nothing
        Return New EmailDeliveryResult() With {.Status = If(Mode = "ok", EmailTransportOperationStatus.Succeeded, EmailTransportOperationStatus.Rejected), .Code = "X"}
    End Function

    Public Function VerifyConnection(ByVal connectionString As String, ByVal aziendaId As Integer, ByVal purpose As String,
                                     ByVal correlationId As String) As EmailConnectionVerificationResult Implements IEmailTransport.VerifyConnection
        Return Nothing
    End Function
End Class

Public Module ContactReceiptHarness
    Private _checks As Integer
    Private _failures As Integer

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        _checks += 1
        If condition Then Return
        _failures += 1
        Console.WriteLine("FAIL " & code)
    End Sub

    Private Function Brand(ByVal name As String) As KeepStoreEmailBrandInfo
        Return New KeepStoreEmailBrandInfo() With {.CompanyName = name, .SupportEmail = "info@" & name.ToLowerInvariant() & ".example.it",
                                                   .SiteUrl = "https://" & name.ToLowerInvariant() & ".example.it/", .LogoWeb = name.ToLowerInvariant() & ".png"}
    End Function

    Private Function SendNow(ByVal limiter As KeepStoreContactReceiptLimiter, ByVal transport As ReceiptTransport, ByVal company As Integer,
                             ByVal name As String, ByVal address As String, ByVal ip As String, ByVal now As DateTime) As String
        Return KeepStoreContactReceipt.Send(New TenantEmailDeliveryService(transport, "db"), limiter, Sub(work As Action) work(), company, Brand(name), address, ip, now)
    End Function

    Public Function Main() As Integer
        Dim t0 As New DateTime(2026, 12, 27, 10, 0, 0, DateTimeKind.Utc)

        ' il messaggio
        Dim transport As New ReceiptTransport()
        Dim limiter As New KeepStoreContactReceiptLimiter()
        Check(SendNow(limiter, transport, 1, "ZZAlfa", " mario@cliente.example.it ", "203.0.113.1", t0) = "QUEUED", "SEND_QUEUED")
        Check(transport.Sent.Count = 1 AndAlso transport.Sent(0) = "1|CONTACT_RECEIPT|to=mario@cliente.example.it|cc=0|bcc=0|reply=0|admin=False|shop=False", "ONE_RECIPIENT_NO_COPIES " & String.Join(";", transport.Sent.ToArray()))
        Check(transport.LastBody.Contains("ZZAlfa") AndAlso transport.LastBody.Contains("zzalfa.png") AndAlso Not transport.LastBody.Contains("ZZBeta"), "BRAND_A")
        Check(transport.LastBody.IndexOf("mario", StringComparison.OrdinalIgnoreCase) < 0 AndAlso transport.LastBody.IndexOf("cliente.example", StringComparison.OrdinalIgnoreCase) < 0, "NO_VISITOR_DATA_IN_BODY")
        Check(transport.LastBody.Contains("ignora"), "IGNORE_LINE")
        SendNow(limiter, transport, 2, "ZZBeta", "anna@cliente.example.it", "203.0.113.2", t0)
        Check(transport.Sent.Count = 2 AndAlso transport.LastBody.Contains("ZZBeta") AndAlso transport.LastBody.IndexOf("zzalfa", StringComparison.OrdinalIgnoreCase) < 0, "BRAND_B")
        Check(KeepStoreContactReceipt.Render(Nothing).HtmlBody.Length > 0, "RENDER_WITHOUT_BRAND")

        ' la conferma non parte dentro la richiesta: viene messa in coda
        Dim pending As New List(Of Action)()
        Dim queued As New ReceiptTransport()
        KeepStoreContactReceipt.Send(New TenantEmailDeliveryService(queued, "db"), New KeepStoreContactReceiptLimiter(), Sub(work As Action) pending.Add(work), 1, Brand("ZZAlfa"), "q@cliente.example.it", "203.0.113.9", t0)
        Check(queued.Sent.Count = 0 AndAlso pending.Count = 1, "NOT_SENT_INSIDE_THE_REQUEST")
        pending(0)()
        Check(queued.Sent.Count = 1, "SENT_BY_THE_QUEUE")

        ' errori: mai fuori, mai l'indirizzo nel registro
        For Each mode As String In New String() {"throw", "null", "rejected"}
            Dim broken As New ReceiptTransport() With {.Mode = mode}
            Dim escaped As Boolean = False
            Try
                SendNow(New KeepStoreContactReceiptLimiter(), broken, 1, "ZZAlfa", "mario@cliente.example.it", "203.0.113.1", t0)
            Catch
                escaped = True
            End Try
            Check(Not escaped, "ERROR_ESCAPED_" & mode)
        Next
        Dim queueEscaped As Boolean = False
        Dim queueResult As String = String.Empty
        Try
            queueResult = KeepStoreContactReceipt.Send(New TenantEmailDeliveryService(transport, "db"), New KeepStoreContactReceiptLimiter(), Sub(work As Action) Throw New InvalidOperationException("mario@cliente.example.it"), 1, Brand("ZZAlfa"), "mario@cliente.example.it", "203.0.113.1", t0)
        Catch
            queueEscaped = True
        End Try
        Check(Not queueEscaped AndAlso queueResult = "FAILED", "QUEUE_ERROR_ESCAPED")
        Check(SendNow(limiter, transport, 0, "ZZAlfa", "zero@cliente.example.it", "203.0.113.1", t0) = "INVALID" AndAlso SendNow(limiter, transport, 1, "ZZAlfa", "  ", "203.0.113.1", t0) = "INVALID", "INVALID_INPUT")
        SyncLock KeepStoreLog.Lines
            For Each line As String In KeepStoreLog.Lines
                Check(line.IndexOf("mario", StringComparison.OrdinalIgnoreCase) < 0 AndAlso Not line.Contains("203.0.113"), "LOG_WITHOUT_PERSONAL_DATA")
            Next
            Check(KeepStoreLog.Lines.Count > 0, "LOG_WRITTEN")
        End SyncLock

        ' limite per indirizzo: 2 in 24 ore, finestra mobile, stesse caselle scritte in modi diversi, unico fra le aziende
        Dim a As New KeepStoreContactReceiptLimiter()
        Check(a.TryReserve(1, "Mario@Cliente.example.it", "203.0.113.1", t0) = "OK", "ADDRESS_1")
        Check(a.TryReserve(2, " mario+spam@cliente.example.it ", "203.0.113.2", t0.AddHours(23)) = "OK", "ADDRESS_2")
        Check(a.TryReserve(1, "mario@cliente.example.it", "203.0.113.3", t0.AddHours(23.5)) = "ADDRESS_LIMIT", "ADDRESS_3_REFUSED")
        Check(a.TryReserve(1, "mario@cliente.example.it", "203.0.113.4", t0.AddHours(24).AddMinutes(1)) = "OK", "ADDRESS_ROLLING_ADMITS_ONE")
        Check(a.TryReserve(1, "mario@cliente.example.it", "203.0.113.5", t0.AddHours(24).AddMinutes(2)) = "ADDRESS_LIMIT", "ADDRESS_ROLLING_REFUSES_NEXT")
        Check(a.TryReserve(1, "altro@cliente.example.it", "203.0.113.5", t0.AddHours(24).AddMinutes(2)) = "OK", "OTHER_ADDRESS_FREE")

        ' limite per collegamento: 10 in un'ora; IPv4 scritto come IPv6 e stessa rete IPv6 contano insieme; i rifiuti non consumano le altre quote
        Dim b As New KeepStoreContactReceiptLimiter()
        For i As Integer = 1 To 10
            Check(b.TryReserve(1, "u" & i.ToString() & "@c.example.it", If(i Mod 2 = 0, "203.0.113.7", "::ffff:203.0.113.7"), t0) = "OK", "IP_" & i.ToString())
        Next
        Check(b.TryReserve(1, "u11@c.example.it", "203.0.113.7", t0.AddMinutes(1)) = "IP_LIMIT", "IP_11_REFUSED")
        Check(b.TryReserve(1, "u11@c.example.it", "203.0.113.8", t0.AddMinutes(1)) = "OK" AndAlso b.TryReserve(1, "u11@c.example.it", "203.0.113.9", t0.AddMinutes(1)) = "OK", "REFUSAL_DOES_NOT_CONSUME_ADDRESS")
        Check(b.TryReserve(1, "u12@c.example.it", "203.0.113.7", t0.AddMinutes(61)) = "OK", "IP_AFTER_ONE_HOUR")
        Dim v6 As New KeepStoreContactReceiptLimiter()
        For i As Integer = 1 To 10
            v6.TryReserve(1, "v" & i.ToString() & "@c.example.it", "2001:db8:1:2::" & i.ToString(), t0)
        Next
        Check(v6.TryReserve(1, "v11@c.example.it", "2001:db8:1:2:ffff::1", t0) = "IP_LIMIT", "IPV6_SAME_NETWORK")
        Check(v6.TryReserve(1, "v11@c.example.it", "2001:db8:1:3::1", t0) = "OK", "IPV6_OTHER_NETWORK")
        Check(v6.TryReserve(1, "v12@c.example.it", Nothing, t0) = "OK", "IP_MISSING")

        ' tetto per azienda: 30 in un'ora, aziende isolate
        Dim c As New KeepStoreContactReceiptLimiter()
        For i As Integer = 1 To 30
            Check(c.TryReserve(1, "w" & i.ToString() & "@c.example.it", "198.51.100." & i.ToString(), t0) = "OK", "COMPANY_" & i.ToString())
        Next
        Check(c.TryReserve(1, "w31@c.example.it", "198.51.100.31", t0) = "COMPANY_LIMIT", "COMPANY_31_REFUSED")
        Check(c.TryReserve(2, "w31@c.example.it", "198.51.100.31", t0) = "OK", "OTHER_COMPANY_FREE")
        Check(c.TryReserve(1, "w32@c.example.it", "198.51.100.32", t0.AddMinutes(61)) = "OK", "COMPANY_AFTER_ONE_HOUR")
        Check(c.EntryCount(t0.AddHours(30)) = 0, "MEMORY_IS_RELEASED")

        ' richieste contemporanee: esattamente 2 conferme
        Dim d As New KeepStoreContactReceiptLimiter()
        Dim admitted As Integer = 0
        Using gate As New ManualResetEvent(False)
            Dim threads As New List(Of Thread)()
            For i As Integer = 1 To 16
                Dim ip As String = "192.0.2." & i.ToString()
                Dim item As New Thread(Sub()
                                           gate.WaitOne()
                                           If d.TryReserve(1, "same@c.example.it", ip, t0) = "OK" Then Interlocked.Increment(admitted)
                                       End Sub)
                threads.Add(item)
                item.Start()
            Next
            gate.Set()
            For Each item As Thread In threads
                item.Join()
            Next
        End Using
        Check(admitted = 2, "CONCURRENT_REQUESTS")

        Console.WriteLine("CONTACT_RECEIPT_HARNESS checks=" & _checks.ToString() & " failures=" & _failures.ToString())
        Return If(_failures = 0, 0, 1)
    End Function
End Module
