Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Diagnostics
Imports System.Globalization
Imports System.IO
Imports System.Net
Imports System.Text
Imports System.Xml

' SITE-CARD-STATUS-QUERY-1A: il sito chiede alla banca l'esito di un pagamento con carta rimasto senza risposta (servizio CallReadTrxS2S, sola lettura).
' Il negozio deve essere autorizzato dalla banca a questo servizio: se non lo e, la risposta e «servizio negato» e tutto resta come prima.
' Nel dubbio la risposta non e mai «pagato»: decide il negozio dal pannello della banca.

Public Enum CardBankAnswerKind
    Unknown = 0
    Unreachable = 1
    ServiceDenied = 2
    NotFound = 3
    Refused = 4
    Cancelled = 5
    Authorized = 6
    PartlyCollected = 7
    NotMatching = 8
    Paid = 9
End Enum

Public NotInheritable Class CardBankAnswer
    Public Property Kind As CardBankAnswerKind = CardBankAnswerKind.Unknown
    ' Codice della banca o del collegamento, per il registro: solo lettere, cifre e trattini.
    Public Property Code As String = String.Empty
    Public Property Reference As String = String.Empty
    Public Property BankTransactionId As String = String.Empty
    Public Property AuthorizationCode As String = String.Empty
    Public Property Currency As String = String.Empty
    Public Property Amount As Decimal
    Public Property AuthorizedAt As DateTime
End Class

Public NotInheritable Class BancaSellaStatusQuery
    Private Sub New()
    End Sub

    Private Const Endpoint As String = "https://ecomms2s.sella.it/gestpay/gestpayws/WSs2s.asmx"
    Private Const ServiceNamespace As String = "https://ecomms2s.sella.it/"
    Private Const SoapNamespace As String = "http://schemas.xmlsoap.org/soap/envelope/"
    Private Const MaxBytes As Integer = 262144
    Public Const TimeoutMilliseconds As Integer = 10000

    Public Shared Function Ask(ByVal shopLogin As String, ByVal reference As String) As CardBankAnswer
        Return AskAt(Endpoint, shopLogin, reference, TimeoutMilliseconds)
    End Function

    ' Non lancia mai. L'indirizzo e un parametro solo per le prove.
    Public Shared Function AskAt(ByVal address As String, ByVal shopLogin As String, ByVal reference As String, ByVal timeout As Integer) As CardBankAnswer
        Try
            Dim clock As Stopwatch = Stopwatch.StartNew()
            ' TLS 1.2 si aggiunge a quelli gia attivi: l'impostazione vale per tutto il sito.
            ServicePointManager.SecurityProtocol = ServicePointManager.SecurityProtocol Or CType(3072, SecurityProtocolType)
            Dim request As HttpWebRequest = CType(WebRequest.Create(address), HttpWebRequest)
            request.Method = "POST"
            request.ContentType = "text/xml; charset=utf-8"
            request.Headers("SOAPAction") = """" & ServiceNamespace & "callReadTrxS2S"""
            request.AllowAutoRedirect = False
            request.Timeout = timeout
            request.ReadWriteTimeout = timeout
            Dim body As Byte() = BuildRequest(shopLogin, reference)
            request.ContentLength = body.Length
            Using stream As Stream = request.GetRequestStream()
                stream.Write(body, 0, body.Length)
            End Using
            Using response As HttpWebResponse = CType(request.GetResponse(), HttpWebResponse)
                If response.StatusCode <> HttpStatusCode.OK Then Return Failed("HTTP" & CInt(response.StatusCode).ToString(CultureInfo.InvariantCulture))
                Using source As Stream = response.GetResponseStream()
                    Using copy As New MemoryStream()
                        Dim buffer(8191) As Byte
                        Do
                            Dim count As Integer = source.Read(buffer, 0, buffer.Length)
                            If count <= 0 Then Exit Do
                            copy.Write(buffer, 0, count)
                            If copy.Length > MaxBytes Then Return Failed("TROPPO-LUNGA")
                            If clock.ElapsedMilliseconds > timeout Then Return Failed("TEMPO")
                        Loop
                        copy.Position = 0
                        Return Interpret(copy, reference)
                    End Using
                End Using
            End Using
        Catch ex As WebException
            Dim response As HttpWebResponse = TryCast(ex.Response, HttpWebResponse)
            Dim code As String = If(response Is Nothing, ex.Status.ToString(), "HTTP" & CInt(response.StatusCode).ToString(CultureInfo.InvariantCulture))
            If response IsNot Nothing Then response.Close()
            Return Failed(code)
        Catch ex As Exception
            Return Failed(ex.GetType().Name)
        End Try
    End Function

    Private Shared Function Failed(ByVal code As String) As CardBankAnswer
        Return New CardBankAnswer() With {.Kind = CardBankAnswerKind.Unreachable, .Code = SafeCode(code)}
    End Function

    Private Shared Function BuildRequest(ByVal shopLogin As String, ByVal reference As String) As Byte()
        Using memory As New MemoryStream()
            Using writer As XmlWriter = XmlWriter.Create(memory, New XmlWriterSettings() With {.Encoding = New UTF8Encoding(False)})
                writer.WriteStartElement("soap", "Envelope", SoapNamespace)
                writer.WriteStartElement("soap", "Body", SoapNamespace)
                writer.WriteStartElement("callReadTrxS2S", ServiceNamespace)
                writer.WriteElementString("shopLogin", ServiceNamespace, shopLogin)
                writer.WriteElementString("shopTransactionId", ServiceNamespace, reference)
                writer.WriteEndElement()
                writer.WriteEndElement()
                writer.WriteEndElement()
            End Using
            Return memory.ToArray()
        End Using
    End Function

    Public Shared Function Interpret(ByVal response As String, ByVal reference As String) As CardBankAnswer
        Using memory As New MemoryStream(Encoding.UTF8.GetBytes(If(response, String.Empty)))
            Return Interpret(memory, reference)
        End Using
    End Function

    Private Shared Function Interpret(ByVal response As Stream, ByVal reference As String) As CardBankAnswer
        Dim answer As New CardBankAnswer() With {.Code = "FORMATO"}
        Dim document As New XmlDocument() With {.XmlResolver = Nothing}
        Try
            Using reader As XmlReader = XmlReader.Create(response, New XmlReaderSettings() With {.DtdProcessing = DtdProcessing.Prohibit, .XmlResolver = Nothing})
                document.Load(reader)
            End Using
        Catch ex As XmlException
            Return answer
        End Try
        Dim names As New XmlNamespaceManager(document.NameTable)
        names.AddNamespace("s", SoapNamespace)
        names.AddNamespace("b", ServiceNamespace)
        Dim found As XmlNodeList = document.SelectNodes("/s:Envelope/s:Body/b:callReadTrxS2SResponse/b:callReadTrxS2SResult/GestPayS2S", names)
        If found.Count <> 1 Then Return answer
        Dim root As XmlNode = found(0)
        Dim values As New Dictionary(Of String, String)(StringComparer.Ordinal)
        For Each name As String In New String() {"TransactionType", "TransactionResult", "TransactionState", "ShopTransactionID", "BankTransactionID", "AuthorizationCode", "Currency", "ErrorCode"}
            Dim nodes As XmlNodeList = root.SelectNodes(name)
            If nodes.Count > 1 Then Return answer
            values(name) = If(nodes.Count = 1, nodes(0).InnerText.Trim(), String.Empty)
        Next
        answer.Code = SafeCode(values("ErrorCode"))

        ' Prima i problemi del servizio: non dicono nulla sul pagamento.
        Select Case values("ErrorCode")
            Case "1131", "1142", "4100"
                answer.Kind = CardBankAnswerKind.ServiceDenied
                Return answer
            Case "2011"
                answer.Kind = CardBankAnswerKind.NotFound
                Return answer
        End Select
        If values("TransactionType") <> "QUERYTX" OrElse Not String.Equals(values("ShopTransactionID"), reference, StringComparison.Ordinal) Then Return answer
        answer.Reference = reference
        answer.BankTransactionId = values("BankTransactionID")
        answer.AuthorizationCode = values("AuthorizationCode")
        answer.Currency = values("Currency")
        Dim state As String = values("TransactionState")
        If values("TransactionResult") = "KO" Then
            ' Carta rifiutata: la banca la dichiara in stato AUT, con il suo numero di operazione. Ogni altro KO resta un errore.
            If state = "AUT" AndAlso answer.BankTransactionId.Length > 0 AndAlso answer.Code.Length > 0 AndAlso answer.Code <> "0" AndAlso answer.Code <> "9999" AndAlso answer.Code <> "2013" Then answer.Kind = CardBankAnswerKind.Refused
            Return answer
        End If
        If values("TransactionResult") <> "OK" OrElse values("ErrorCode") <> "0" Then Return answer
        ReadEvents(root, state, answer)
        Return answer
    End Function

    ' Pagato = una sola autorizzazione e un solo incasso dello stesso importo, senza annulli ne storni.
    Private Shared Sub ReadEvents(ByVal root As XmlNode, ByVal state As String, ByVal answer As CardBankAnswer)
        Dim authorizations As New List(Of XmlNode)()
        Dim collections As New List(Of XmlNode)()
        Dim cancelled As Boolean = state = "CAN" OrElse state = "STO"
        Dim strange As Boolean = False
        For Each item As XmlNode In root.SelectNodes("Events/event")
            Select Case Text(item, "eventtype")
                Case "AUT"
                    authorizations.Add(item)
                Case "MOV"
                    collections.Add(item)
                Case "CAN", "STO", "REQ"
                    cancelled = True
                Case "PRE"
                Case Else
                    strange = True
            End Select
        Next
        If cancelled Then
            answer.Kind = CardBankAnswerKind.Cancelled
            Return
        End If
        Dim authorized As Decimal, collected As Decimal, moment As DateTime
        If strange OrElse authorizations.Count <> 1 OrElse Not TryAmount(authorizations(0), authorized) Then Return
        If state = "AUT" OrElse state = "PRE" Then
            answer.Kind = CardBankAnswerKind.Authorized
            Return
        End If
        If state <> "MOV" Then Return
        If collections.Count <> 1 OrElse Not TryAmount(collections(0), collected) OrElse collected <> authorized Then
            answer.Kind = CardBankAnswerKind.PartlyCollected
            Return
        End If
        If answer.AuthorizationCode.Length = 0 OrElse answer.BankTransactionId.Length = 0 OrElse answer.Currency.Length = 0 OrElse
           Not DateTime.TryParseExact(Text(authorizations(0), "eventdate"), New String() {"dd/MM/yy HH:mm:ss", "dd/MM/yyyy HH:mm:ss"}, CultureInfo.InvariantCulture, DateTimeStyles.None, moment) Then Return
        answer.Amount = authorized
        answer.AuthorizedAt = moment
        answer.Kind = CardBankAnswerKind.Paid
    End Sub

    Private Shared Function Text(ByVal parent As XmlNode, ByVal name As String) As String
        Dim nodes As XmlNodeList = parent.SelectNodes(name)
        Return If(nodes.Count = 1, nodes(0).InnerText.Trim(), String.Empty)
    End Function

    Private Shared Function TryAmount(ByVal item As XmlNode, ByRef amount As Decimal) As Boolean
        Return Decimal.TryParse(Text(item, "eventamount"), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, amount) AndAlso amount > 0D
    End Function

    Private Shared Function SafeCode(ByVal value As String) As String
        Dim clean As New StringBuilder()
        For Each c As Char In If(value, String.Empty)
            If clean.Length < 40 AndAlso ((c >= "0"c AndAlso c <= "9"c) OrElse (c >= "A"c AndAlso c <= "Z"c) OrElse (c >= "a"c AndAlso c <= "z"c) OrElse c = "-"c) Then clean.Append(c)
        Next
        Return clean.ToString()
    End Function
End Class
