Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Net
Imports System.Net.Sockets
Imports System.Security.Cryptography
Imports System.Text
Imports System.Threading
Imports System.Web.Hosting

' CONTACT-RECEIPT-1A: conferma di ricezione a chi scrive da Contattaci. Testo fisso, senza nome, oggetto o messaggio di chi scrive: la pagina e pubblica
' e l'indirizzo lo scrive chiunque, quindi l'e-mail non deve poter portare testo altrui a terzi. Un errore qui non riguarda mai il messaggio al negozio.
Public NotInheritable Class KeepStoreContactReceipt
    Public Const Classification As String = "CONTACT_RECEIPT"

    Private Shared ReadOnly SharedLimiter As New KeepStoreContactReceiptLimiter()

    Private Sub New()
    End Sub

    ' Usa soltanto campi del modello presenti da sempre: il file si puo pubblicare da solo.
    Public Shared Function Render(ByVal brand As KeepStoreEmailBrandInfo) As KeepStoreEmailRenderResult
        Dim model As New KeepStoreEmailMessageModel()
        model.Brand = If(brand, New KeepStoreEmailBrandInfo())
        model.Title = "Abbiamo ricevuto il tuo messaggio"
        model.StatusBadge = "Messaggio ricevuto"
        model.Preheader = "Il tuo messaggio dal modulo Contattaci del sito ci " & ChrW(232) & " arrivato."
        model.Intro = "Grazie per averci scritto. Il tuo messaggio dal modulo Contattaci del sito ci " & ChrW(232) & " arrivato."
        model.BodyLines.Add("Ti risponderemo il prima possibile all'indirizzo e-mail che hai indicato.")
        model.BodyLines.Add("Se non sei stato tu a scriverci, ignora questa e-mail: non devi fare nulla.")
        model.FooterNote = "Conferma automatica inviata dopo l'uso del modulo Contattaci del sito."
        Return KeepStoreEmailRenderer.Render(model)
    End Function

    Public Shared Sub Send(ByVal companyId As Integer, ByVal brand As KeepStoreEmailBrandInfo, ByVal address As String, ByVal ip As String)
        Try
            Send(New TenantEmailDeliveryService(), SharedLimiter, AddressOf EnqueueOnHost, companyId, brand, address, ip, DateTime.UtcNow)
        Catch ex As Exception
            Record("FAILED", ex.GetType().Name)
        End Try
    End Sub

    ' QUEUED, INVALID, FAILED oppure il limite raggiunto. La quota si consuma prima della spedizione e non torna se la spedizione fallisce.
    Friend Shared Function Send(ByVal service As ITenantEmailDeliveryService, ByVal limiter As KeepStoreContactReceiptLimiter, ByVal enqueue As Action(Of Action),
                                ByVal companyId As Integer, ByVal brand As KeepStoreEmailBrandInfo, ByVal address As String, ByVal ip As String,
                                ByVal nowUtc As DateTime) As String
        Try
            Dim target As String = If(address, String.Empty).Trim()
            If companyId <= 0 OrElse target.Length = 0 Then Return Record("INVALID", String.Empty)
            Dim outcome As String = limiter.TryReserve(companyId, target, ip, nowUtc)
            If outcome <> "OK" Then Return Record(outcome, String.Empty)

            Dim rendered As KeepStoreEmailRenderResult = Render(brand)
            Dim message As New TenantEmailDeliveryRequest() With {
                .AziendaId = companyId,
                .CorrelationId = "receipt-" & Guid.NewGuid().ToString("N"),
                .Classification = Classification,
                .Subject = "Abbiamo ricevuto il tuo messaggio",
                .HtmlBody = rendered.HtmlBody,
                .PlainTextBody = rendered.PlainTextBody
            }
            ' DisplayName vuoto e non Nothing: la consegna precedente a EMAIL-RECIPIENT-NAME-1A si fermava sul nome mancante.
            message.ToRecipients.Add(New TenantEmailRecipient() With {.Address = target, .DisplayName = String.Empty})
            enqueue(Sub() Deliver(service, message))
            Return "QUEUED"
        Catch ex As Exception
            Return Record("FAILED", ex.GetType().Name)
        End Try
    End Function

    Private Shared Sub Deliver(ByVal service As ITenantEmailDeliveryService, ByVal message As TenantEmailDeliveryRequest)
        Try
            Dim result As EmailDeliveryResult = service.Deliver(message)
            If result Is Nothing OrElse result.Status <> EmailTransportOperationStatus.Succeeded Then Record("FAILED", If(result Is Nothing, "NULL", result.Code))
        Catch ex As Exception
            Record("FAILED", ex.GetType().Name)
        End Try
    End Sub

    ' La risposta al cliente non aspetta la posta: la spedizione gira dopo, nella coda di ASP.NET.
    Private Shared Sub EnqueueOnHost(ByVal work As Action)
        HostingEnvironment.QueueBackgroundWorkItem(Sub(token As CancellationToken) work())
    End Sub

    ' Solo codici: mai l'indirizzo, il collegamento o il testo di un errore.
    Private Shared Function Record(ByVal outcome As String, ByVal detail As String) As String
        Try
            KeepStoreLog.Info("contattaci", "receipt=" & outcome & If(String.IsNullOrEmpty(detail), String.Empty, " detail=" & detail), Nothing)
        Catch
        End Try
        Return outcome
    End Function
End Class

' Freno agli invii ripetuti, in memoria: per casella (unico fra le aziende), per collegamento e per azienda. I rifiuti non consumano quote e non scrivono
' nulla, quindi il tetto per azienda limita anche la memoria usata. Le chiavi sono impronte con una chiave casuale del processo, non indirizzi leggibili.
Friend NotInheritable Class KeepStoreContactReceiptLimiter
    Private Const MaxPerAddressDay As Integer = 2
    Private Const MaxPerIpHour As Integer = 10
    Private Const MaxPerCompanyHour As Integer = 30
    Private Shared ReadOnly AddressWindow As TimeSpan = TimeSpan.FromHours(24)
    Private Shared ReadOnly HourWindow As TimeSpan = TimeSpan.FromHours(1)

    Private ReadOnly _sync As New Object()
    Private ReadOnly _secret As Byte() = NewSecret()
    Private ReadOnly _addresses As New Dictionary(Of String, List(Of DateTime))(StringComparer.Ordinal)
    Private ReadOnly _hourly As New Dictionary(Of String, List(Of DateTime))(StringComparer.Ordinal)

    Friend Function TryReserve(ByVal companyId As Integer, ByVal address As String, ByVal ip As String, ByVal nowUtc As DateTime) As String
        Dim addressKey As String = Fingerprint("A|" & NormalizeAddress(address))
        Dim ipKey As String = Fingerprint("I|" & NormalizeIp(ip))
        Dim companyKey As String = Fingerprint("C|" & companyId.ToString(CultureInfo.InvariantCulture))
        SyncLock _sync
            RemoveExpired(_addresses, nowUtc - AddressWindow)
            RemoveExpired(_hourly, nowUtc - HourWindow)
            If CountOf(_addresses, addressKey) >= MaxPerAddressDay Then Return "ADDRESS_LIMIT"
            If CountOf(_hourly, ipKey) >= MaxPerIpHour Then Return "IP_LIMIT"
            If CountOf(_hourly, companyKey) >= MaxPerCompanyHour Then Return "COMPANY_LIMIT"
            AddTo(_addresses, addressKey, nowUtc)
            AddTo(_hourly, ipKey, nowUtc)
            AddTo(_hourly, companyKey, nowUtc)
            Return "OK"
        End SyncLock
    End Function

    Friend Function EntryCount(ByVal nowUtc As DateTime) As Integer
        SyncLock _sync
            RemoveExpired(_addresses, nowUtc - AddressWindow)
            RemoveExpired(_hourly, nowUtc - HourWindow)
            Return _addresses.Count + _hourly.Count
        End SyncLock
    End Function

    ' nome+qualcosa@dominio arriva alla stessa casella di nome@dominio.
    Private Shared Function NormalizeAddress(ByVal value As String) As String
        Dim text As String = If(value, String.Empty).Trim().ToLowerInvariant()
        Dim at As Integer = text.LastIndexOf("@"c)
        Dim plus As Integer = text.IndexOf("+"c)
        If plus > 0 AndAlso plus < at Then text = text.Substring(0, plus) & text.Substring(at)
        Return text
    End Function

    ' Una rete IPv6 domestica ha milioni di indirizzi: conta il prefisso di 64 bit.
    Private Shared Function NormalizeIp(ByVal value As String) As String
        Dim parsed As IPAddress = Nothing
        If Not IPAddress.TryParse(If(value, String.Empty).Trim(), parsed) Then Return "unknown"
        If parsed.IsIPv4MappedToIPv6 Then parsed = parsed.MapToIPv4()
        If parsed.AddressFamily = AddressFamily.InterNetworkV6 Then Return "6:" & BitConverter.ToString(parsed.GetAddressBytes(), 0, 8)
        Return "4:" & parsed.ToString()
    End Function

    Private Function Fingerprint(ByVal value As String) As String
        Using mac As New HMACSHA256(_secret)
            Return Convert.ToBase64String(mac.ComputeHash(Encoding.UTF8.GetBytes(value)))
        End Using
    End Function

    Private Shared Function NewSecret() As Byte()
        Dim bytes(31) As Byte
        Using generator As RandomNumberGenerator = RandomNumberGenerator.Create()
            generator.GetBytes(bytes)
        End Using
        Return bytes
    End Function

    Private Shared Function CountOf(ByVal store As Dictionary(Of String, List(Of DateTime)), ByVal key As String) As Integer
        Dim times As List(Of DateTime) = Nothing
        Return If(store.TryGetValue(key, times), times.Count, 0)
    End Function

    Private Shared Sub AddTo(ByVal store As Dictionary(Of String, List(Of DateTime)), ByVal key As String, ByVal value As DateTime)
        Dim times As List(Of DateTime) = Nothing
        If Not store.TryGetValue(key, times) Then
            times = New List(Of DateTime)()
            store.Add(key, times)
        End If
        times.Add(value)
    End Sub

    Private Shared Sub RemoveExpired(ByVal store As Dictionary(Of String, List(Of DateTime)), ByVal limit As DateTime)
        For Each key As String In New List(Of String)(store.Keys)
            Dim times As List(Of DateTime) = store(key)
            times.RemoveAll(Function(moment As DateTime) moment <= limit)
            If times.Count = 0 Then store.Remove(key)
        Next
    End Sub
End Class
