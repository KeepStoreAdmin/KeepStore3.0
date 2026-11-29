Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.IO
Imports System.Net
Imports System.Net.Sockets
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Threading
Imports System.Web
Imports System.Web.Hosting

' META-CAPI-1B. Conversions API di Meta: lo stesso Purchase del browser inviato anche dal server, con lo stesso event_id (id del documento) per la deduplicazione.
' Questo file contiene le parti PURE e provabili (regole, payload, deposito del token, trasporto, coda, invio). L'aggancio al sito e in KeepStoreMetaConversionsSender.vb.
' Contratto (pagine ufficiali di Meta lette il 28/11/2026): POST https://graph.facebook.com/<versione>/<pixel>/events con data=<array JSON> e access_token nel CORPO;
' event_time = momento dell'evento (UTC, secondi; oltre 7 giorni Meta rifiuta tutto); event_source_url obbligatorio per gli eventi web; dedup con event_name + event_id.
' Nessun dato anagrafico: solo IP pubblico, user agent, cookie _fbp/_fbc validati, valore e id articolo come il browser. Il token non entra mai in log, URL o esiti.
Public NotInheritable Class KeepStoreMetaConversions
    Private Sub New()
    End Sub

    Public Const EnabledSettingName As String = "KeepStore.MetaConversionsApi.Enabled"
    Public Const ConsentSinceSettingName As String = "KeepStore.MetaConversionsApi.ConsentSince"
    ' Versione dell'API Graph dell'esempio ufficiale letto il 28/11/2026 (ogni versione vale almeno due anni).
    Public Const GraphVersion As String = "v27.0"
    Public Const MaxUserAgent As Integer = 512

    Private Shared ReadOnly FbpRegex As New Regex("^fb\.[0-9]\.[0-9]{10,13}\.[0-9]{1,20}\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly FbcRegex As New Regex("^fb\.[0-9]\.[0-9]{10,13}\.[A-Za-z0-9_\-]{1,500}\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly EpochOrigin As New DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)

    Public Shared Function IsEnabledText(ByVal text As String) As Boolean
        Return text IsNot Nothing AndAlso String.Equals(text.Trim(), "true", StringComparison.OrdinalIgnoreCase)
    End Function

    Public Shared Function IsEnabled() As Boolean
        Try
            Return IsEnabledText(Convert.ToString(ConfigurationManager.AppSettings(EnabledSettingName), CultureInfo.InvariantCulture))
        Catch
            Return False
        End Try
    End Function

    ' Data minima del consenso (yyyy-MM-dd, UTC) in epoca: 0 = nessuna data impostata, -1 = valore non valido (nessun invio).
    Public Shared Function ParseConsentSince(ByVal text As String) As Long
        If String.IsNullOrWhiteSpace(text) Then Return 0L
        Dim d As DateTime
        If Not DateTime.TryParseExact(text.Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal Or DateTimeStyles.AdjustToUniversal, d) Then Return -1L
        Return CLng(Math.Floor((d - EpochOrigin).TotalSeconds))
    End Function

    Public Shared Function IsConsentRecentEnough(ByVal consentEpoch As Long, ByVal sinceEpoch As Long) As Boolean
        If sinceEpoch < 0L OrElse consentEpoch <= 0L Then Return False
        If sinceEpoch = 0L Then Return True
        Return consentEpoch >= sinceEpoch
    End Function

    ' Solo un indirizzo pubblico (normalizzato); privato, loopback, link-local, locale univoco, CGNAT, multicast, vuoto o con piu indirizzi = stringa vuota.
    ' Le intestazioni inoltrate dal proxy non si leggono mai (le scrive il client): dietro un proxy l'indirizzo e quello del proxy (privato) e quindi si omette.
    Public Shared Function PublicClientIp(ByVal raw As String) As String
        If raw Is Nothing Then Return String.Empty
        Dim t As String = raw.Trim()
        If t.Length = 0 OrElse t.Contains(",") OrElse t.Contains(" ") Then Return String.Empty
        Dim a As IPAddress = Nothing
        If Not IPAddress.TryParse(t, a) Then Return String.Empty
        If a.AddressFamily = AddressFamily.InterNetworkV6 AndAlso a.IsIPv4MappedToIPv6 Then a = a.MapToIPv4()
        If a.AddressFamily = AddressFamily.InterNetwork Then
            Dim b As Byte() = a.GetAddressBytes()
            If b(0) = 10 OrElse b(0) = 127 OrElse b(0) = 0 OrElse b(0) >= 224 Then Return String.Empty
            If b(0) = 172 AndAlso b(1) >= 16 AndAlso b(1) <= 31 Then Return String.Empty
            If b(0) = 192 AndAlso b(1) = 168 Then Return String.Empty
            If b(0) = 169 AndAlso b(1) = 254 Then Return String.Empty
            If b(0) = 100 AndAlso b(1) >= 64 AndAlso b(1) <= 127 Then Return String.Empty
            Return a.ToString()
        End If
        If a.AddressFamily = AddressFamily.InterNetworkV6 Then
            If IPAddress.IPv6Loopback.Equals(a) OrElse IPAddress.IPv6Any.Equals(a) OrElse a.IsIPv6LinkLocal OrElse a.IsIPv6SiteLocal OrElse a.IsIPv6Multicast Then Return String.Empty
            Dim b As Byte() = a.GetAddressBytes()
            If (b(0) And &HFE) = &HFC Then Return String.Empty
            Return a.ToString()
        End If
        Return String.Empty
    End Function

    Public Shared Function CleanUserAgent(ByVal raw As String) As String
        If raw Is Nothing Then Return String.Empty
        Dim sb As New StringBuilder(Math.Min(raw.Length, MaxUserAgent * 2))
        For Each ch As Char In raw
            If AscW(ch) < 32 OrElse AscW(ch) = 127 Then sb.Append(" "c) Else sb.Append(ch)
        Next
        Dim t As String = sb.ToString().Trim()
        If t.Length > MaxUserAgent Then t = t.Substring(0, MaxUserAgent)
        Return t
    End Function

    Public Shared Function CleanFbp(ByVal raw As String) As String
        If raw Is Nothing OrElse raw.Length > 64 OrElse Not FbpRegex.IsMatch(raw) Then Return String.Empty
        Return raw
    End Function

    Public Shared Function CleanFbc(ByVal raw As String) As String
        If raw Is Nothing OrElse raw.Length > 530 OrElse Not FbcRegex.IsMatch(raw) Then Return String.Empty
        Return raw
    End Function

    Private Shared Function IsAllowedSourceUrl(ByVal url As String) As Boolean
        If String.IsNullOrEmpty(url) OrElse url.Contains("?") OrElse url.Contains("#") Then Return False
        Dim u As Uri = Nothing
        If Not Uri.TryCreate(url, UriKind.Absolute, u) OrElse u.Scheme <> Uri.UriSchemeHttps OrElse u.UserInfo.Length > 0 Then Return False
        Return String.Equals(u.AbsolutePath, "/ordine.aspx", StringComparison.OrdinalIgnoreCase) OrElse String.Equals(u.AbsolutePath, "/documentidettaglio.aspx", StringComparison.OrdinalIgnoreCase)
    End Function

    Private Shared Sub AppendJsonString(ByVal sb As StringBuilder, ByVal value As String)
        sb.Append(""""c)
        For Each ch As Char In value
            Select Case ch
                Case """"c : sb.Append("\""")
                Case "\"c : sb.Append("\\")
                Case Else
                    If AscW(ch) < 32 Then
                        sb.Append("\u").Append(AscW(ch).ToString("x4", CultureInfo.InvariantCulture))
                    Else
                        sb.Append(ch)
                    End If
            End Select
        Next
        sb.Append(""""c)
    End Sub

    ' L'array JSON del parametro data (un evento), oppure stringa vuota. Valore e articoli dalla STESSA regola del browser (KeepStoreMetaPixel.TryGetPurchaseValues).
    Public Shared Function BuildEventJson(ByVal documentId As Integer, ByVal total As Decimal, ByVal articleIds As IList(Of Integer), ByVal eventTime As Long,
                                          ByVal sourceUrl As String, ByVal clientIp As String, ByVal userAgent As String, ByVal fbp As String, ByVal fbc As String) As String
        If documentId <= 0 OrElse eventTime <= 0L OrElse String.IsNullOrEmpty(userAgent) OrElse Not IsAllowedSourceUrl(sourceUrl) Then Return String.Empty
        Dim valueText As String = Nothing
        Dim ids As List(Of Integer) = Nothing
        If Not KeepStoreMetaPixel.TryGetPurchaseValues(total, articleIds, valueText, ids) Then Return String.Empty
        Dim inv As CultureInfo = CultureInfo.InvariantCulture
        Dim sb As New StringBuilder()
        sb.Append("[{""event_name"":""Purchase"",""event_time"":").Append(eventTime.ToString(inv))
        sb.Append(",""event_id"":").Append("""").Append(documentId.ToString(inv)).Append("""")
        sb.Append(",""action_source"":""website"",""event_source_url"":")
        AppendJsonString(sb, sourceUrl)
        sb.Append(",""user_data"":{")
        Dim first As Boolean = True
        For Each pair As KeyValuePair(Of String, String) In New KeyValuePair(Of String, String)() {
                New KeyValuePair(Of String, String)("client_ip_address", clientIp), New KeyValuePair(Of String, String)("client_user_agent", userAgent),
                New KeyValuePair(Of String, String)("fbp", fbp), New KeyValuePair(Of String, String)("fbc", fbc)}
            If String.IsNullOrEmpty(pair.Value) Then Continue For
            If Not first Then sb.Append(",")
            first = False
            sb.Append("""").Append(pair.Key).Append(""":")
            AppendJsonString(sb, pair.Value)
        Next
        sb.Append("},""custom_data"":{""currency"":""EUR"",""value"":").Append(valueText)
        If ids.Count > 0 Then
            sb.Append(",""content_ids"":[")
            For i As Integer = 0 To ids.Count - 1
                If i > 0 Then sb.Append(",")
                sb.Append("""").Append(ids(i).ToString(inv)).Append("""")
            Next
            sb.Append("],""content_type"":""product""")
        End If
        sb.Append("}}]")
        Return sb.ToString()
    End Function

    Public Shared Function BuildFormBody(ByVal json As String, ByVal token As String) As String
        Return "data=" & HttpUtility.UrlEncode(json) & "&access_token=" & HttpUtility.UrlEncode(token)
    End Function

    Public Shared Function EventsUrl(ByVal pixelId As String) As String
        If String.IsNullOrEmpty(pixelId) OrElse KeepStoreMetaPixel.ParsePixelId(pixelId) <> pixelId Then Return String.Empty
        Return "https://graph.facebook.com/" & GraphVersion & "/" & pixelId & "/events"
    End Function

    ' Un invio (eseguito dalla coda, fuori dalla richiesta): token letto adesso, un solo tentativo, mai un'eccezione; l'esito e un codice senza dati sensibili.
    Friend Shared Function Dispatch(ByVal job As MetaCapiJob, ByVal root As String, ByVal webRoot As String, ByVal transport As IKeepStoreMetaTransport) As String
        Try
            If job Is Nothing OrElse transport Is Nothing Then Return "JOB_INVALID"
            Dim url As String = EventsUrl(job.PixelId)
            If url.Length = 0 Then Return "PIXEL_INVALID"
            Dim token As String = Nothing
            Dim state As MetaCapiTokenState = KeepStoreMetaConversionsCredential.Read(root, webRoot, job.DatabaseIdentity, job.CompanyId, job.PixelId, token)
            If state = MetaCapiTokenState.Missing Then Return "TOKEN_MISSING"
            If state = MetaCapiTokenState.Invalid Then Return "TOKEN_INVALID"
            If state <> MetaCapiTokenState.Found OrElse token Is Nothing Then Return "TOKEN_UNAVAILABLE"
            Dim body As String = BuildFormBody(job.Json, token)
            token = Nothing
            Dim status As Integer
            Try
                status = transport.Post(url, body)
            Catch
                Return "SEND_FAILED"
            Finally
                body = Nothing
            End Try
            If status >= 200 AndAlso status < 300 Then Return "SENT_" & status.ToString(CultureInfo.InvariantCulture)
            Return "REJECTED_" & status.ToString(CultureInfo.InvariantCulture)
        Catch
            Return "DISPATCH_FAILED"
        End Try
    End Function
End Class

' Un evento pronto: tutto fissato nella richiesta (nessun riferimento a HttpContext, Request o Session).
Public NotInheritable Class MetaCapiJob
    Public ReadOnly DatabaseIdentity As String
    Public ReadOnly CompanyId As Integer
    Public ReadOnly PixelId As String
    Public ReadOnly DocumentId As Integer
    Public ReadOnly Json As String
    Public Sub New(ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String, ByVal documentId As Integer, ByVal json As String)
        Me.DatabaseIdentity = databaseIdentity
        Me.CompanyId = companyId
        Me.PixelId = pixelId
        Me.DocumentId = documentId
        Me.Json = json
    End Sub
End Class

Public Interface IKeepStoreMetaTransport
    Function Post(ByVal url As String, ByVal body As String) As Integer
End Interface

Public Interface IKeepStoreBackgroundQueue
    Sub Enqueue(ByVal work As Action)
End Interface

' Coda di ASP.NET (HostingEnvironment, .NET 4.5.2+): il lavoro gira fuori dalla richiesta; se l'applicazione si spegne prima, l'evento si perde (dichiarato).
Public NotInheritable Class HostingBackgroundQueue
    Implements IKeepStoreBackgroundQueue
    Public Sub Enqueue(ByVal work As Action) Implements IKeepStoreBackgroundQueue.Enqueue
        HostingEnvironment.QueueBackgroundWorkItem(Sub(ct As CancellationToken) work())
    End Sub
End Class

' Trasporto reale: 5 s di connessione e di lettura, nessun redirect, risposta letta al massimo 4 KB e scartata, TLS 1.2 aggiunto (mai tolto) come in bancasella.aspx.vb.
Public NotInheritable Class HttpMetaTransport
    Implements IKeepStoreMetaTransport

    Public Function Post(ByVal url As String, ByVal body As String) As Integer Implements IKeepStoreMetaTransport.Post
        ServicePointManager.SecurityProtocol = ServicePointManager.SecurityProtocol Or CType(3072, SecurityProtocolType)
        Dim request As HttpWebRequest = DirectCast(WebRequest.Create(url), HttpWebRequest)
        request.Method = "POST"
        request.ContentType = "application/x-www-form-urlencoded"
        request.Timeout = 5000
        request.ReadWriteTimeout = 5000
        request.AllowAutoRedirect = False
        request.ServicePoint.Expect100Continue = False
        Dim bytes As Byte() = Encoding.UTF8.GetBytes(body)
        request.ContentLength = bytes.Length
        Using stream As Stream = request.GetRequestStream()
            stream.Write(bytes, 0, bytes.Length)
        End Using
        Array.Clear(bytes, 0, bytes.Length)
        Try
            Using response As HttpWebResponse = DirectCast(request.GetResponse(), HttpWebResponse)
                Drain(response)
                Return CInt(response.StatusCode)
            End Using
        Catch ex As WebException
            If ex.Response Is Nothing Then Throw
            Using response As HttpWebResponse = DirectCast(ex.Response, HttpWebResponse)
                Drain(response)
                Return CInt(response.StatusCode)
            End Using
        End Try
    End Function

    Private Shared Sub Drain(ByVal response As HttpWebResponse)
        Using s As Stream = response.GetResponseStream()
            If s Is Nothing Then Return
            Dim buffer(1023) As Byte
            Dim total As Integer = 0
            While total < 4096
                Dim n As Integer = s.Read(buffer, 0, buffer.Length)
                If n <= 0 Then Exit While
                total += n
            End While
        End Using
    End Sub
End Class

Public Enum MetaCapiTokenState
    Found = 0
    Missing = 1
    Invalid = 2
    Unavailable = 3
End Enum

' Deposito del token per azienda e pixel sul nucleo DPAPI comune (dominio KSMCAPI1 / KeepStore.MetaConversionsToken.v1). Contesto = <identita database>|<azienda>|<pixel>:
' un file copiato su un'altra azienda o su un altro pixel non si decifra. La sola barriera sulla macchina resta l'ACL della cartella (provisioning: task META-CAPI-1C).
Public NotInheritable Class KeepStoreMetaConversionsCredential
    Private Sub New()
    End Sub

    Public Const DefaultRoot As String = "C:\ProgramData\KeepStore\MetaConversions"
    ' META-CAPI-1C: la connessione da cui si calcola l'identita del database (la stessa per il sito e per lo script che deposita il token).
    Public Const ConnectionStringName As String = "EntropicConnectionString"
    Private Shared ReadOnly IdentityRegex As New Regex("^[0-9a-f]{64}\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly TokenRegex As New Regex("^[\x21-\x7E]{20,1024}\z", RegexOptions.CultureInvariant)
    Private Shared ReadOnly Domain As KeepStoreDpapiSecretDomain = KeepStoreDpapiSecretDomain.ForMetaConversionsToken()

    Public Shared Function BuildContext(ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As String
        If databaseIdentity Is Nothing OrElse Not IdentityRegex.IsMatch(databaseIdentity) Then Return String.Empty
        If companyId <= 0 OrElse String.IsNullOrEmpty(pixelId) OrElse KeepStoreMetaPixel.ParsePixelId(pixelId) <> pixelId Then Return String.Empty
        Return databaseIdentity & "|" & companyId.ToString(CultureInfo.InvariantCulture) & "|" & pixelId
    End Function

    Public Shared Function BuildPath(ByVal root As String, ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As String
        If BuildContext(databaseIdentity, companyId, pixelId).Length = 0 Then Throw New ArgumentException("META_CAPI_CONTEXT_INVALID")
        Dim rootFull As String = Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar) & Path.DirectorySeparatorChar
        Dim candidate As String = Path.GetFullPath(Path.Combine(rootFull, databaseIdentity, companyId.ToString(CultureInfo.InvariantCulture), pixelId & ".bin"))
        If Not candidate.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase) Then Throw New InvalidOperationException("META_CAPI_PATH_ESCAPE")
        Return candidate
    End Function

    Friend Shared Function Read(ByVal root As String, ByVal webRoot As String, ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String, ByRef token As String) As MetaCapiTokenState
        token = Nothing
        Dim context As String = BuildContext(databaseIdentity, companyId, pixelId)
        If context.Length = 0 Then Return MetaCapiTokenState.Invalid
        Try
            If Not IsRootOutsideWebApplication(root, webRoot) Then Return MetaCapiTokenState.Unavailable
            Dim filePath As String = BuildPath(root, databaseIdentity, companyId, pixelId)
            If Not File.Exists(filePath) Then Return MetaCapiTokenState.Missing
            Dim envelope As Byte() = File.ReadAllBytes(filePath)
            Return CheckEnvelope(envelope, databaseIdentity, companyId, pixelId, token)
        Catch ex As UnauthorizedAccessException
            Return MetaCapiTokenState.Unavailable
        Catch ex As IOException
            Return MetaCapiTokenState.Unavailable
        Catch
            Return MetaCapiTokenState.Unavailable
        End Try
    End Function

    ' META-CAPI-1C: la regola del token, UNA sola per il sito e per lo script che lo deposita (tramite Tools\KeepStoreMetaConversionsTokenBridge.vb).
    Friend Shared Function IsValidTokenText(ByVal text As String) As Boolean
        Return text IsNot Nothing AndAlso TokenRegex.IsMatch(text)
    End Function

    ' Decifratura e regola su un envelope gia in memoria: la usa Read e lo script la usa PRIMA di scrivere il file.
    Friend Shared Function CheckEnvelope(ByVal envelope As Byte(), ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String, ByRef token As String) As MetaCapiTokenState
        token = Nothing
        Dim context As String = BuildContext(databaseIdentity, companyId, pixelId)
        If context.Length = 0 OrElse envelope Is Nothing Then Return MetaCapiTokenState.Invalid
        Dim clear As Byte() = Nothing
        Try
            If KeepStoreDpapiSecretDeposit.Unprotect(Domain, envelope, context, clear) <> KeepStoreDpapiUnprotectStatus.Ok OrElse clear Is Nothing Then Return MetaCapiTokenState.Invalid
            Dim text As String = Encoding.UTF8.GetString(clear)
            If Not IsValidTokenText(text) Then Return MetaCapiTokenState.Invalid
            token = text
            Return MetaCapiTokenState.Found
        Catch
            Return MetaCapiTokenState.Invalid
        Finally
            If clear IsNot Nothing Then Array.Clear(clear, 0, clear.Length)
        End Try
    End Function

    Friend Shared Function ProtectBytes(ByVal tokenBytes As Byte(), ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As Byte()
        Dim context As String = BuildContext(databaseIdentity, companyId, pixelId)
        If context.Length = 0 Then Throw New ArgumentException("META_CAPI_CONTEXT_INVALID")
        Return KeepStoreDpapiSecretDeposit.Protect(Domain, tokenBytes, context)
    End Function

    Friend Shared Function ProtectForFixture(ByVal token As String, ByVal databaseIdentity As String, ByVal companyId As Integer, ByVal pixelId As String) As Byte()
        Return ProtectBytes(Encoding.UTF8.GetBytes(token), databaseIdentity, companyId, pixelId)
    End Function

    Private Shared Function IsRootOutsideWebApplication(ByVal root As String, ByVal webRoot As String) As Boolean
        Try
            If String.IsNullOrWhiteSpace(webRoot) Then Return True
            Dim webFull As String = Path.GetFullPath(webRoot).TrimEnd(Path.DirectorySeparatorChar) & Path.DirectorySeparatorChar
            Dim rootFull As String = Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar) & Path.DirectorySeparatorChar
            Return Not rootFull.StartsWith(webFull, StringComparison.OrdinalIgnoreCase)
        Catch
            Return False
        End Try
    End Function
End Class
