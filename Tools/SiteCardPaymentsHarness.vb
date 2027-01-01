Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Reflection
Imports System.Web
Imports System.Web.UI
Imports MySql.Data.MySqlClient

' SITE-CARD-PAYMENTS-1A: usato da Test-SiteCardPayments.ps1. OrderTail e costruito dal test con i pezzi veri di ordine.aspx.vb; la banca e finta.
Namespace it.sella.ecomms2s
    Public Class WSCryptDecrypt
        Public Shared Xml As String = ""
        Public Function Decrypt(ByVal login As String, ByVal text As String) As System.Xml.XmlNode
            If Xml = "" Then Throw New System.Net.WebException("banca simulata non raggiungibile")
            Dim document As New System.Xml.XmlDocument()
            document.LoadXml(Xml)
            Return document.DocumentElement
        End Function
    End Class
End Namespace

Partial Class BancaSella_comunication
    Protected form1 As New System.Web.UI.HtmlControls.HtmlForm()
    Public Sub RunLoad()
        form1_Load(Nothing, EventArgs.Empty)
    End Sub
End Class

Partial Class BancaSella_responseClient
    Public Sub RunLoad()
        BancaSella_responseClientError_Load(Nothing, EventArgs.Empty)
    End Sub
End Class

Public Class SessionBag
    Private ReadOnly values As New Dictionary(Of String, Object)()
    Default Public Property Item(ByVal key As String) As Object
        Get
            Dim value As Object = Nothing
            values.TryGetValue(key, value)
            Return value
        End Get
        Set(ByVal value As Object)
            values(key) = value
        End Set
    End Property
End Class

Module SiteCardPayments
    Private okText As String
    Private ReadOnly downText As String = "server=127.0.0.1;port=9;uid=x;database=x;Connection Timeout=2"
    Private total As Integer, failed As Integer

    Private Sub Check(ByVal name As String, ByVal actual As String, ByVal expected As String)
        total += 1
        If actual = expected Then
            Console.WriteLine("PASS " & name)
        Else
            failed += 1
            Console.WriteLine("FAIL " & name & " | trovato=" & actual & " | atteso=" & expected)
        End If
    End Sub

    Private Sub Use(ByVal text As String)
        Dim setting As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
        GetType(ConfigurationElement).GetField("_bReadOnly", BindingFlags.NonPublic Or BindingFlags.Instance).SetValue(setting, False)
        setting.ConnectionString = text
    End Sub

    Private Function Q(ByVal sql As String) As String
        Using connection As New MySqlConnection(okText)
            connection.Open()
            Using command As New MySqlCommand(sql, connection)
                Return Convert.ToString(command.ExecuteScalar(), CultureInfo.InvariantCulture)
            End Using
        End Using
    End Function

    Private Sub Seed()
        For Each table As String In {"documenti", "documentipie", "documentiplus", "bancasella_tentativi", "bancasella_ordini_pagati", "bancasella_impostazioni_azienda", "bancasella_log", "pagamentitipo", "tipodocumenti"}
            Q("TRUNCATE " & table)
        Next
        Q("INSERT INTO pagamentitipo VALUES (47,3,0),(20,0,1),(12,2,1)")
        Q("INSERT INTO tipodocumenti VALUES (4,1,1,1),(2,1,1,0)")
        Q("INSERT INTO bancasella_impostazioni_azienda (AziendeId,PagamentiTipoId,shopLogin,Attivo) VALUES (1,47,'NEGOZIO',1),(2,47,'ALTRO',1)")
        Dim rows As String() = {"7,109.80,1,4,47", "8,50,1,4,47", "9,50,1,4,47", "10,122,1,4,47", "11,50,1,4,47", "12,10.005,1,4,47", "13,50,1,2,47", "14,50,1,4,20", "15,50,2,4,47", "16,50,1,4,47", "17,50,1,4,47", "18,50,1,4,47", "19,50,1,4,47", "20,50,1,4,47", "21,50,1,4,12", "22,50,1,4,12", "23,50,1,4,47", "24,50,1,4,47", "25,50,1,4,47", "26,50,1,4,47", "27,50,1,4,47", "28,50,1,4,47", "29,50,1,4,47"}
        For Each row As String In rows
            Dim p As String() = row.Split(","c)
            Q("INSERT INTO documenti (id,AziendeId,UtentiId,TipoDocumentiId,NDocumento,DataDocumento,PagamentiTipoId,Pagato,StatiId,StatoPagamentoWeb,OrigineOrdine,Ordine_Web) VALUES (" &
              p(0) & "," & p(2) & ",5," & p(3) & "," & (300 + CInt(p(0))).ToString() & ",CURDATE()," & p(4) & ",0,1,1,'WEB',1)")
            Q("INSERT INTO documentipie (DocumentiId,TotaleDocumento,CausaliPortoId) VALUES (" & p(0) & "," & p(1) & ",0)")
            Q("INSERT INTO documentiplus (DocumentiId,Assicurazione,Spedizione,Pagamento) VALUES (" & p(0) & ",0,0,0)")
        Next
    End Sub

    ' La coda vera dell'ordine: controllo del totale e scritture nella transazione, poi avvio della carta. Restituisce indirizzo, contesto ed esito.
    Private Function Place(ByVal id As Integer, ByVal draftTotal As Decimal, Optional ByVal online As Integer = 3, Optional ByVal failAfterCommit As Boolean = False, Optional ByVal coupon As String = "") As String
        Dim tail As New OrderTail() With {.PagamentoOnLine = online, .FailAfterCommit = failAfterCommit}
        tail.Session("Ordine_BancaSellaGestPay_ShopId") = If(online = 3, "NEGOZIO", "")
        ' Valori di sessione volutamente sbagliati: l'importo deve venire dal documento.
        tail.Session("Ordine_Totale_Documento") = 1D : tail.Session("Ordine_TotaleBuonoSconto") = -12.2D : tail.Session("Ordine_TotaleBuonoScontoImponibile") = -10D
        tail.Session("Coupon_Codice_Controllo") = coupon
        OrderTail.Completed = Nothing
        Using connection As New MySqlConnection(okText)
            connection.Open()
            tail.Place(300 + id, id, draftTotal, connection)
        End Using
        Return tail.Describe()
    End Function

    Private Function Replay(ByVal id As Integer, Optional ByVal coupon As String = "", Optional ByVal userId As Long = 5) As String
        Dim tail As New OrderTail()
        tail.Session("Coupon_Codice_Controllo") = coupon
        OrderTail.Completed = New OrderDurableIdempotencyRecord() With {.Status = OrderDurableClaimStatus.CompletedReplay, .DocumentiId = id, .DocumentoMemorizzato = 300 + id}
        tail.Again(userId)
        Return tail.Describe()
    End Function

    Private Function Pay(ByVal id As Integer, ByVal amount As String) As String
        Dim number As String = (300 + id).ToString() & "/" & DateTime.Now.Year.ToString()
        Return "banca " & id.ToString() & " " & amount & " " & number & " contesto " & amount
    End Function

    Private Function Reply(ByVal info As String, ByVal amount As String, ByVal code As String, Optional ByVal result As String = "OK") As String
        Return "<GestPayCryptDecrypt><TransactionResult>" & result & "</TransactionResult><ShopTransactionID>1/2026</ShopTransactionID><AuthorizationCode>" & code &
            "</AuthorizationCode><BankTransactionID>1</BankTransactionID><Currency>242</Currency><Amount>" & amount & "</Amount><CustomInfo>" & info & "</CustomInfo></GestPayCryptDecrypt>"
    End Function

    Private Function Info(ByVal id As Integer) As String
        Return "iddocumento=" & id.ToString() & "*P1*sito=prova.test"
    End Function

    Private Function Notify(ByVal xml As String, Optional ByVal login As String = "NEGOZIO") As String
        it.sella.ecomms2s.WSCryptDecrypt.Xml = xml
        Dim context As New HttpContext(New HttpRequest("comunication.aspx", "http://prova.test/BancaSella/comunication.aspx", "a=" & login & "&b=xx"), New HttpResponse(New System.IO.StringWriter()))
        HttpContext.Current = context
        Dim target As New BancaSella_comunication()
        GetType(Page).GetField("_request", BindingFlags.NonPublic Or BindingFlags.Instance).SetValue(target, context.Request)
        GetType(Page).GetField("_response", BindingFlags.NonPublic Or BindingFlags.Instance).SetValue(target, context.Response)
        GetType(Page).GetField("_context", BindingFlags.NonPublic Or BindingFlags.Instance).SetValue(target, context)
        target.RunLoad()
        HttpContext.Current = Nothing
        Return context.Response.StatusCode.ToString()
    End Function

    Private Sub Fill(ByVal target As Page, ByVal context As HttpContext)
        For Each pair As KeyValuePair(Of String, Object) In New Dictionary(Of String, Object) From {{"_request", context.Request}, {"_response", context.Response}, {"_context", context}}
            GetType(Page).GetField(pair.Key, BindingFlags.NonPublic Or BindingFlags.Instance).SetValue(target, pair.Value)
        Next
    End Sub

    ' Tentativo di pagamento gia avviato; restituisce il riferimento che la banca rimanda.
    Private Function Started(ByVal id As Integer, Optional ByVal amount As String = "50", Optional ByVal shop As String = "NEGOZIO") As String
        Q("INSERT INTO bancasella_tentativi (DocumentiId,AziendeId,UtentiId,ShopLogin,Importo,Valuta,Stato,DataAvvio) VALUES (" & id.ToString() & ",1,5,'" & shop & "'," & amount & ",'242','AVVIATO',NOW())")
        Return Info(id) & "*P1*tentativo=" & Q("SELECT MAX(id) FROM bancasella_tentativi")
    End Function

    ' La pagina vera del ritorno: dove finisce il cliente.
    Private Function GoBack(ByVal xml As String, Optional ByVal login As String = "NEGOZIO") As String
        it.sella.ecomms2s.WSCryptDecrypt.Xml = xml
        Dim context As New HttpContext(New HttpRequest("responseClient.aspx", "http://prova.test/BancaSella/responseClient.aspx", "a=" & login & "&b=xx"), New HttpResponse(New System.IO.StringWriter()))
        context.ApplicationInstance = New HttpApplication()
        context.Request.ContentEncoding = System.Text.Encoding.UTF8
        context.Request.Browser = New HttpBrowserCapabilities() With {.Capabilities = New System.Collections.Hashtable()}
        GetType(HttpResponse).GetField("_context", BindingFlags.NonPublic Or BindingFlags.Instance).SetValue(context.Response, context)
        HttpContext.Current = context
        Dim target As New BancaSella_responseClient()
        Fill(target, context)
        target.RunLoad()
        HttpContext.Current = Nothing
        Dim place As String = If(context.Response.RedirectLocation, "")
        Return If(place.Contains("documentidettaglio.aspx?id="), "ordine " & place.Substring(place.IndexOf("payreturn=") + 10), "fermo")
    End Function

    Private Function State(ByVal id As Integer) As String
        Return " pagato=" & Q("SELECT Pagato FROM documenti WHERE id=" & id.ToString()) & " incassi=" & Q("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=" & id.ToString())
    End Function

    Private Function Notice(ByVal xml As String, Optional ByVal login As String = "NEGOZIO", Optional ByVal delivered As Boolean = False) As String
        Dim document As New System.Xml.XmlDocument()
        document.LoadXml(xml)
        Dim fields As BancaSellaDecrypted = BancaSellaCallback.ReadFields(document.DocumentElement)
        Dim decision As BancaSellaCallbackDecision = BancaSellaCallback.ProcessServerCallback(okText, login, fields)
        Dim key As String = BancaSellaCallback.UnlinkedNoticeKey(decision, fields)
        Dim due As Boolean = BancaSellaCallback.ShopNotice(decision, fields).Length > 0 AndAlso Not BancaSellaCallback.NoticeAlreadySent(okText, key)
        If due AndAlso delivered AndAlso key.Length > 0 Then BancaSellaCallback.WriteLog(okText, "", key)
        Return decision.Action.ToString() & If(due, " avviso azienda " & decision.NoticeCompanyId.ToString(), " senza avviso")
    End Function

    Function Main(ByVal args As String()) As Integer
        System.Threading.Thread.CurrentThread.CurrentCulture = New CultureInfo("it-IT")
        okText = "Server=.;Protocol=pipe;Pipe Name=" & args(0) & ";User Id=ks_prova;Database=" & args(1) & ";SslMode=None;Connection Timeout=8"
        Try
            Use(okText)
            Seed()

            ' A: importo
            Check("A1 col buono: alla banca va il totale del documento", Place(7, 109.8D), Pay(7, "109.80"))
            Check("A2 senza buono", Place(10, 122D), Pay(10, "122.00"))
            Check("A3 mezzo centesimo verso l'alto", Place(12, 10.01D), Pay(12, "10.01"))
            Check("A4 totale diverso da quello confermato: nessun ordine", Place(11, 49.99D) & Q("SELECT CONCAT(' porto ',CausaliPortoId) FROM documentipie WHERE DocumentiId=11"), "carrello annullato porto 0")
            Check("A5 bonifico: il controllo della carta non blocca", Place(14, 49.99D, 0), "conferma")
            Check("A6 spunte e porto scritti con l'ordine", Q("SELECT CONCAT(CausaliPortoId,Assicurazione,Spedizione,Pagamento) FROM documentipie p JOIN documentiplus x ON x.DocumentiId=p.DocumentiId WHERE p.DocumentiId=7"), "2111")

            ' C: dopo il commit e doppio invio
            Check("C1 errore dopo l'ordine: si va alla banca", Place(16, 50D, 3, True), Pay(16, "50.00"))
            Check("C2 doppio invio: si va alla banca", Replay(8), Pay(8, "50.00"))
            Check("C3 doppio invio di un bonifico", Replay(14), "conferma")
            Check("C4 doppio invio di un preventivo", Replay(13), "conferma")
            Check("C5 doppio invio di un coupon", Replay(8, "X1"), "conferma")
            Check("C6 ordine di un altro cliente", Replay(8, "", 6), "conferma")
            Check("C7 ordine di un'altra azienda", Replay(15), "conferma")
            Q("UPDATE documenti SET Pagato=1 WHERE id=17")
            Check("C8 ordine gia pagato", Replay(17), "conferma")
            Q("INSERT INTO bancasella_tentativi (DocumentiId,AziendeId,UtentiId,ShopLogin,Importo,Valuta,Stato,DataAvvio) VALUES (18,1,5,'NEGOZIO',50,'242','AVVIATO',NOW())")
            Check("C9 carta gia avviata", Replay(18), "conferma")
            Q("UPDATE documenti SET DataDocumento=DATE_SUB(CURDATE(), INTERVAL 2 DAY) WHERE id=19")
            Check("C10 ordine di un altro giorno, pagamento successivo non ammesso", Replay(19), "conferma")
            Use(downText)
            Check("C11 database assente: resta la conferma", Replay(8), "conferma")
            Use(okText)

            Check("C12 PayPal con ordine creato prima, doppio invio: si va a PayPal", Replay(21), "paypal 21 contesto PAYPAL 21 0.00")
            Q("INSERT INTO paypal_checkout_transazioni (DocumentiId,TentativoNo,CurrentSlot,AziendeId,PagamentiTipoId,PayPalAccountId,PayPalOrderId,Stato,Importo,Valuta,CreateRequestId,CaptureRequestId) VALUES (21,1,1,1,12,1,'O1','CREATED',50,'EUR','c','k')")
            Check("C14 PayPal gia aperto: si riprende lo stesso", Replay(21), "paypal 21 contesto PAYPAL 21 0.00")
            Q("UPDATE paypal_checkout_transazioni SET TentativoNo=2")
            Check("C15 PayPal al secondo tentativo: dal dettaglio ordine", Replay(21), "conferma")
            Q("UPDATE paypal_checkout_transazioni SET TentativoNo=1, Stato='CANCELED'")
            Check("C16 PayPal annullato dal cliente: dal dettaglio ordine", Replay(21), "conferma")
            Q("TRUNCATE paypal_checkout_transazioni")
            Q("UPDATE documenti SET Pagato=1 WHERE id=22")
            Check("C13 PayPal gia pagato", Replay(22), "conferma")

            ' B: notifica della banca
            Check("B1 registrata", Notify(Reply(Info(8), "50.00", "C1")) & State(8), "200 pagato=1 incassi=1")
            Check("B2 ripetuta: una riga sola", Notify(Reply(Info(8), "50.00", "C1")) & State(8), "200 pagato=1 incassi=1")
            Q("RENAME TABLE bancasella_ordini_pagati TO da_parte")
            Dim answer As String = Notify(Reply(Info(9), "50.00", "C2"))
            Q("RENAME TABLE da_parte TO bancasella_ordini_pagati")
            Check("B3 registrazione fallita: da ripetere", answer & State(9), "500 pagato=0 incassi=0")
            Use(downText)
            Check("B4 database assente: da ripetere", Notify(Reply(Info(9), "50.00", "C2")), "500")
            Use(okText)
            Check("B5 servizio della banca assente: da ripetere", Notify(""), "500")
            Check("B6 risposta di solo errore: da ripetere", Notify("<GestPayCryptDecrypt><TransactionResult>KO</TransactionResult><ErrorCode>9999</ErrorCode></GestPayCryptDecrypt>"), "500")
            Check("B7 la ripetizione dopo i guasti paga una volta", Notify(Reply(Info(9), "50.00", "C2")) & State(9), "200 pagato=1 incassi=1")
            Check("B8 coupon: nessuna ripetizione", Notify(Reply("iddocumento=coupon-5*P1*sito=x", "1.00", "C3")), "200")
            Check("B9 documento inesistente: rifiuto definitivo", Notify(Reply(Info(999), "1.00", "C4")), "200")
            Check("B10 negozio non configurato: rifiuto definitivo", Notify(Reply(Info(9), "50.00", "C2"), "IGNOTO"), "200")
            Check("B11 carta rifiutata: registrata", Notify(Reply(Info(20), "50.00", "", "KO")) & State(20) & Q("SELECT CONCAT(' stato=',StatoPagamentoWeb) FROM documenti WHERE id=20"), "200 pagato=0 incassi=0 stato=3")

            ' D: importo diverso e avvisi al negozio
            Check("D1 importo diverso: incasso registrato, da controllare", Notify(Reply(Info(7), "112.00", "C5")) & State(7) & Q("SELECT CONCAT(' ',UltimoEsitoPagamentoWeb) FROM documenti WHERE id=7"), "200 pagato=0 incassi=1 " & BancaSellaCallback.ReviewOutcome)
            Check("D2 stessa notifica ripetuta: nessun secondo avviso", Notice(Reply(Info(7), "112.00", "C5")), "RecordForReview senza avviso")
            Check("D3 importo diverso: avviso", Notice(Reply(Info(10), "120.00", "C6")), "RecordForReview avviso azienda 1")
            Check("D4 secondo incasso: avviso", Notice(Reply(Info(8), "50.00", "C7")), "RecordOnlyAlreadyPaid avviso azienda 1")
            Check("D5 pagamento giusto: nessun avviso", Notice(Reply(Info(20), "50.00", "C8")), "MarkPaid senza avviso")
            Check("D6 documento non riconosciuto: avviso all'azienda del negozio", Notice(Reply(Info(999), "1.00", "C9"), "ALTRO", True), "Rejected avviso azienda 2")
            Check("D9 stesso pagamento non collegato ripetuto: nessun secondo avviso", Notice(Reply(Info(999), "1.00", "C9"), "ALTRO"), "Rejected senza avviso")
            Check("D10 altra operazione non collegata: avviso", Notice(Reply(Info(999), "1.00", "D1").Replace("<BankTransactionID>1<", "<BankTransactionID>2<"), "ALTRO"), "Rejected avviso azienda 2")
            Check("D7 coupon: nessun avviso", Notice(Reply("iddocumento=coupon-5*P1*sito=x", "1.00", "C3")), "Rejected senza avviso")
            Check("D8 carta rifiutata: nessun avviso", Notice(Reply(Info(999), "1.00", "", "KO")), "Rejected senza avviso")

            ' E: ritorno del cliente con la notifica della banca persa
            Dim r23 As String = Started(23)
            Check("E1 la notifica si e persa: il ritorno registra il pagamento", GoBack(Reply(r23, "50.00", "E1")) & State(23), "ordine ok pagato=1 incassi=1")
            Check("E2 la notifica arriva dopo: niente doppio e nessun avviso", Notice(Reply(r23, "50.00", "E1")) & State(23), "RecordOnlyAlreadyPaid senza avviso pagato=1 incassi=1")
            Check("E3 ritorno ripetuto: niente doppio", GoBack(Reply(r23, "50.00", "E1")) & State(23), "ordine ok pagato=1 incassi=1")
            Check("E4 senza un tentativo riconosciuto il ritorno non scrive", GoBack(Reply(Info(24), "50.00", "E4")) & State(24) & GoBack(Reply(Info(24) & "*P1*tentativo=1", "50.00", "E4")) & State(24), "ordine ok pagato=0 incassi=0ordine ok pagato=0 incassi=0")
            Dim r24 As String = Started(24, "50", "ALTRO")
            Check("E5 tentativo di un altro negozio: il ritorno non scrive", GoBack(Reply(r24, "50.00", "E5")) & State(24), "ordine ok pagato=0 incassi=0")
            Check("E6 importo diverso: da verificare, mai pagato", GoBack(Reply(Started(25), "49.00", "E6")) & State(25) & Q("SELECT CONCAT(' ',UltimoEsitoPagamentoWeb) FROM documenti WHERE id=25"), "ordine ok pagato=0 incassi=1 " & BancaSellaCallback.ReviewOutcome)
            Dim r26 As String = Started(26)
            Q("UPDATE documenti SET StatiId=3 WHERE id IN (26,27)")
            Check("E7 ordine annullato: incasso registrato, mai pagato", GoBack(Reply(r26, "50.00", "E7")) & State(26), "ordine ok pagato=0 incassi=1")
            Check("E8 la notifica non scavalca il ritorno", Notice(Reply(r26, "50.00", "E7")) & State(26), "RecordForReview senza avviso pagato=0 incassi=1")
            Check("E9 ordine annullato, solo notifica: avviso, mai pagato", Notice(Reply(Info(27), "50.00", "E9")) & State(27), "RecordForReview avviso azienda 1 pagato=0 incassi=1")
            Check("E10 rifiuto dal ritorno: non scrive nulla", GoBack(Reply(Started(28), "50.00", "", "KO")) & State(28) & Q("SELECT CONCAT(' stato=',StatoPagamentoWeb) FROM documenti WHERE id=28"), "ordine ko pagato=0 incassi=0 stato=1")
            Dim direct As BancaSellaCallbackDecision = BancaSellaCallback.ProcessCustomerReturn(okText, "NEGOZIO", New BancaSellaDecrypted() With {.TransactionResult = "KO", .CustomInfo = Info(28) & "*P1*tentativo=" & Q("SELECT MAX(id) FROM bancasella_tentativi")})
            Check("E11 rifiuto passato direttamente: nessuna scrittura", direct.Action.ToString() & Q("SELECT CONCAT(' ',Stato) FROM bancasella_tentativi ORDER BY id DESC LIMIT 1"), "NoChange AVVIATO")
            Dim r29 As String = Started(29)
            Q("RENAME TABLE bancasella_ordini_pagati TO da_parte")
            Dim landed As String = GoBack(Reply(r29, "50.00", "E12"))
            Q("RENAME TABLE da_parte TO bancasella_ordini_pagati")
            Check("E12 registrazione fallita: il cliente arriva comunque al suo ordine", landed & State(29), "ordine ok pagato=0 incassi=0")
            Check("E13 poi la notifica paga una volta", Notify(Reply(r29, "50.00", "E12")) & State(29), "200 pagato=1 incassi=1")
            Check("E14 importo illeggibile su un vecchio avvio: da verificare", Notice(Reply(Info(28), "", "E14")) & State(28), "RecordForReview avviso azienda 1 pagato=0 incassi=1")
        Catch ex As Exception
            failed += 1
            Console.WriteLine("HARNESS_ERROR " & ex.ToString())
        End Try
        Console.WriteLine("SITE_CARD_PAYMENTS CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0 AndAlso total = 57, 0, 1)
    End Function
End Module
