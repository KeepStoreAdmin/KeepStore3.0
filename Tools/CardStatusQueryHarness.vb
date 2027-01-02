Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Diagnostics
Imports System.Globalization
Imports System.IO
Imports System.Net
Imports System.Net.Sockets
Imports System.Text
Imports System.Threading
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-CardStatusQuery.ps1: risposte della banca, collegamento con una banca finta su questo computer e giri del controllo su un MySQL privato.
Module CardStatusQuery
    Private total As Integer = 0
    Private failed As Integer = 0
    Private cs As String
    Private mails As New List(Of String)()
    Private mailOk As Boolean = True
    Private asked As New List(Of String)()
    Private answers As New Dictionary(Of String, String)()
    Private ReadOnly start As DateTime = DateTime.UtcNow
    Private customer As Integer = 100

    Private Sub Check(ByVal name As String, ByVal ok As Boolean)
        total += 1
        If Not ok Then failed += 1
        Console.WriteLine(If(ok, "PASS ", "FAIL ") & name)
    End Sub

    Private Function Ev(ByVal kind As String, ByVal amount As String, Optional ByVal moment As String = Nothing) As String
        Return "<event><eventtype>" & kind & "</eventtype><eventamount>" & amount & "</eventamount><eventdate>" &
               If(moment, DateTime.Now.ToString("dd/MM/yy HH:mm:ss", CultureInfo.InvariantCulture)) & "</eventdate></event>"
    End Function

    Private Function Answer(ByVal reference As String, Optional ByVal result As String = "OK", Optional ByVal state As String = "MOV", Optional ByVal events As String = Nothing,
                            Optional ByVal code As String = "0", Optional ByVal bank As String = "900", Optional ByVal auth As String = "AUTH01", Optional ByVal currency As String = "242",
                            Optional ByVal extra As String = "", Optional ByVal kind As String = "QUERYTX") As String
        Return "<?xml version=""1.0"" encoding=""utf-8""?><soap:Envelope xmlns:soap=""http://schemas.xmlsoap.org/soap/envelope/""><soap:Body><callReadTrxS2SResponse xmlns=""https://ecomms2s.sella.it/"">" &
               "<callReadTrxS2SResult><GestPayS2S xmlns=""""><TransactionType>" & kind & "</TransactionType><TransactionResult>" & result & "</TransactionResult><TransactionState>" & state & "</TransactionState>" &
               "<ShopTransactionID>" & reference & "</ShopTransactionID><BankTransactionID>" & bank & "</BankTransactionID><AuthorizationCode>" & auth & "</AuthorizationCode><Currency>" & currency & "</Currency>" & extra &
               "<Events>" & If(events, Ev("AUT", "12.34") & Ev("MOV", "12.34")) & "</Events><ErrorCode>" & code & "</ErrorCode><ErrorDescription>x</ErrorDescription></GestPayS2S></callReadTrxS2SResult></callReadTrxS2SResponse></soap:Body></soap:Envelope>"
    End Function

    Private Function Kind(ByVal xml As String) As CardBankAnswerKind
        Return BancaSellaStatusQuery.Interpret(xml, "PF1XA").Kind
    End Function

    Private Sub Answers1()
        Dim ok As CardBankAnswer = BancaSellaStatusQuery.Interpret(Answer("PF1XA", events:=Ev("AUT", "12.34", "31/12/26 23:59:58") & Ev("MOV", "12.34")), "PF1XA")
        Check("I01 incassato per intero: pagato, con importo, data e codici", ok.Kind = CardBankAnswerKind.Paid AndAlso ok.Amount = 12.34D AndAlso ok.AuthorizedAt = New DateTime(2026, 12, 31, 23, 59, 58) AndAlso ok.BankTransactionId = "900" AndAlso ok.AuthorizationCode = "AUTH01" AndAlso ok.Currency = "242")
        Check("I02 altro riferimento", Kind(Answer("PF2XA")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1")) = CardBankAnswerKind.Unknown)
        Check("I03 solo autorizzato, o incasso in corso", Kind(Answer("PF1XA", state:="AUT", events:=Ev("AUT", "12.34"))) = CardBankAnswerKind.Authorized AndAlso Kind(Answer("PF1XA", state:="PRE", events:=Ev("AUT", "12.34") & Ev("PRE", "12.34"))) = CardBankAnswerKind.Authorized)
        Check("I04 annullato, stornato, storno chiesto", Kind(Answer("PF1XA", state:="CAN", events:=Ev("AUT", "12.34") & Ev("CAN", "12.34"))) = CardBankAnswerKind.Cancelled AndAlso
              Kind(Answer("PF1XA", events:=Ev("AUT", "12.34") & Ev("MOV", "12.34") & Ev("STO", "12.34"))) = CardBankAnswerKind.Cancelled AndAlso Kind(Answer("PF1XA", events:=Ev("AUT", "12.34") & Ev("MOV", "12.34") & Ev("REQ", "1.00"))) = CardBankAnswerKind.Cancelled AndAlso Kind(Answer("PF1XA", state:="STO")) = CardBankAnswerKind.Cancelled)
        Check("I05 incasso parziale, doppio o assente", Kind(Answer("PF1XA", events:=Ev("AUT", "12.34") & Ev("MOV", "3.00"))) = CardBankAnswerKind.PartlyCollected AndAlso Kind(Answer("PF1XA", events:=Ev("AUT", "12.34") & Ev("MOV", "12.34") & Ev("MOV", "12.34"))) = CardBankAnswerKind.PartlyCollected AndAlso Kind(Answer("PF1XA", events:=Ev("AUT", "12.34"))) = CardBankAnswerKind.PartlyCollected)
        Check("I06 due autorizzazioni, evento sconosciuto, importo o data illeggibili", Kind(Answer("PF1XA", events:=Ev("AUT", "12.34") & Ev("AUT", "12.34") & Ev("MOV", "12.34"))) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", events:=Ev("AUT", "12.34") & Ev("MOV", "12.34") & Ev("NEW", "1"))) = CardBankAnswerKind.Unknown AndAlso
              Kind(Answer("PF1XA", events:=Ev("AUT", "12,34") & Ev("MOV", "12,34"))) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", events:=Ev("AUT", "12.34", "ieri") & Ev("MOV", "12.34"))) = CardBankAnswerKind.Unknown)
        Check("I07 manca valuta, codice o numero dell'operazione", Kind(Answer("PF1XA", currency:="")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", auth:="")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", bank:="")) = CardBankAnswerKind.Unknown)
        Check("I08 rifiutato", Kind(Answer("PF1XA", "KO", "AUT", "", "74")) = CardBankAnswerKind.Refused)
        Check("I09 errori della banca non sono rifiuti", Kind(Answer("PF1XA", "KO", "", "", "9999")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", "KO", "AUT", "", "2013")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", "KO", "AUT", "", "74", bank:="")) = CardBankAnswerKind.Unknown)
        Check("I10 non trovato", Kind(Answer("", "KO", "", "", "2011")) = CardBankAnswerKind.NotFound)
        Check("I11 servizio negato, prima di tutto", Kind(Answer("", "KO", "", "", "1142")) = CardBankAnswerKind.ServiceDenied AndAlso Kind(Answer("PF1XA", "KO", "AUT", "", "4100")) = CardBankAnswerKind.ServiceDenied AndAlso Kind(Answer("", "KO", "", "", "1131")) = CardBankAnswerKind.ServiceDenied)
        Check("I12 campo ripetuto, tipo diverso, OK con errore", Kind(Answer("PF1XA", extra:="<Currency>242</Currency>")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", kind:="OTHER")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA", code:="5")) = CardBankAnswerKind.Unknown)
        Check("I13 testo estraneo, DTD, altro spazio dei nomi", Kind("") = CardBankAnswerKind.Unknown AndAlso Kind("<html>") = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA").Replace("encoding=""utf-8""?>", "encoding=""utf-8""?><!DOCTYPE x>")) = CardBankAnswerKind.Unknown AndAlso Kind(Answer("PF1XA").Replace("GestPayS2S xmlns=""""", "GestPayS2S")) = CardBankAnswerKind.Unknown)
    End Sub

    ' Una banca finta: risponde una volta con il testo dato (dopo l'attesa) e restituisce la richiesta ricevuta.
    Private Function Serve(ByVal reply As String, ByVal waitMs As Integer, ByRef request As String, Optional ByVal drip As Boolean = False) As CardBankAnswer
        Dim listener As New TcpListener(IPAddress.Loopback, 0)
        listener.Start()
        Dim received As String = ""
        Dim worker As New Thread(Sub()
                                     Try
                                         Using client As TcpClient = listener.AcceptTcpClient()
                                             Dim stream As NetworkStream = client.GetStream()
                                             Dim text As New StringBuilder(), buffer(4095) As Byte
                                             Do
                                                 Dim n As Integer = stream.Read(buffer, 0, buffer.Length)
                                                 If n <= 0 Then Exit Do
                                                 text.Append(Encoding.UTF8.GetString(buffer, 0, n))
                                                 If text.ToString().Contains("100-continue") AndAlso Not text.ToString().Contains("</soap:Envelope>") Then
                                                     Dim go As Byte() = Encoding.ASCII.GetBytes("HTTP/1.1 100 Continue" & vbCrLf & vbCrLf)
                                                     stream.Write(go, 0, go.Length)
                                                 End If
                                             Loop Until text.ToString().Contains("</soap:Envelope>")
                                             received = text.ToString()
                                             Thread.Sleep(waitMs)
                                             Dim bytes As Byte() = Encoding.UTF8.GetBytes(reply)
                                             If drip Then
                                                 ' Intestazione subito, corpo un byte alla volta: cosi conta solo il tempo totale.
                                                 Dim head As Integer = reply.IndexOf(vbCrLf & vbCrLf, StringComparison.Ordinal) + 4
                                                 stream.Write(bytes, 0, head)
                                                 For i As Integer = head To bytes.Length - 1
                                                     stream.WriteByte(bytes(i))
                                                     Thread.Sleep(20)
                                                 Next
                                             Else
                                                 stream.Write(bytes, 0, bytes.Length)
                                             End If
                                         End Using
                                     Catch
                                     End Try
                                 End Sub)
        worker.IsBackground = True
        worker.Start()
        Dim result As CardBankAnswer = BancaSellaStatusQuery.AskAt("http://127.0.0.1:" & CType(listener.LocalEndpoint, IPEndPoint).Port.ToString() & "/x", "SHOP<1", "PF1XA", 1000)
        listener.Stop()
        worker.Join(3000)
        request = received
        Return result
    End Function

    Private Function Http(ByVal status As String, ByVal body As String, Optional ByVal header As String = "") As String
        Return "HTTP/1.1 " & status & vbCrLf & header & "Content-Type: text/xml; charset=utf-8" & vbCrLf & "Content-Length: " & Encoding.UTF8.GetByteCount(body).ToString() & vbCrLf & "Connection: close" & vbCrLf & vbCrLf & body
    End Function

    Private Sub Connection1()
        Dim sent As String = ""
        Check("H01 risposta letta dal collegamento", Serve(Http("200 OK", Answer("PF1XA")), 0, sent).Kind = CardBankAnswerKind.Paid)
        Check("H02 domanda come nel manuale, valori protetti", sent.Contains("SOAPAction: ""https://ecomms2s.sella.it/callReadTrxS2S""") AndAlso sent.Contains("<callReadTrxS2S xmlns=""https://ecomms2s.sella.it/""><shopLogin>SHOP&lt;1</shopLogin><shopTransactionId>PF1XA</shopTransactionId></callReadTrxS2S>") AndAlso sent.StartsWith("POST /x"))
        Dim clock As Stopwatch = Stopwatch.StartNew()
        Dim slow As CardBankAnswer = Serve(Http("200 OK", Answer("PF1XA")), 2500, sent)
        Check("H03 banca lenta: nessuna risposta", slow.Kind = CardBankAnswerKind.Unreachable AndAlso slow.Code = "Timeout")
        clock.Restart()
        Dim drop As CardBankAnswer = Serve(Http("200 OK", Answer("PF1XA")), 0, sent, True)
        Check("H04 risposta a goccia: ci si ferma lo stesso", drop.Code = "TEMPO" AndAlso clock.ElapsedMilliseconds < 8000)
        Check("H05 errore del servizio", Serve(Http("500 Error", Answer("PF1XA")), 0, sent).Code = "HTTP500")
        Check("H06 nessun reindirizzamento", Serve(Http("302 Found", Answer("PF1XA"), "Location: http://127.0.0.1:1/" & vbCrLf), 0, sent).Code = "HTTP302")
        Check("H07 risposta enorme", Serve(Http("200 OK", Answer("PF1XA", extra:="<Z>" & New String("z"c, 400000) & "</Z>")), 0, sent).Code = "TROPPO-LUNGA")
        Check("H08 banca spenta", BancaSellaStatusQuery.AskAt("http://127.0.0.1:1/", "S", "PF1XA", 1000).Kind = CardBankAnswerKind.Unreachable)
    End Sub

    Private Function Sql(ByVal text As String) As String
        Using connection As New MySqlConnection(cs)
            connection.Open()
            Using command As New MySqlCommand(text, connection)
                Dim value As Object = command.ExecuteScalar()
                Return If(value Is Nothing OrElse Convert.IsDBNull(value), "", Convert.ToString(value, CultureInfo.InvariantCulture))
            End Using
        End Using
    End Function

    Private Function Row(ByVal minutes As Integer, Optional ByVal state As String = "AVVIATO", Optional ByVal company As Integer = 1, Optional ByVal shop As String = "KSTEST", Optional ByVal bank As String = "", Optional ByVal mark As String = "", Optional ByVal old As Boolean = False) As String
        Dim key As String = If(old, Guid.NewGuid().ToString("N"), BancaSellaPayFirst.NewKey())
        customer += 1
        Sql("INSERT INTO bancasella_checkout_tentativi (Chiave,RequestId,AziendeId,LoginId,UtentiId,ShopLogin,Importo,Valuta,Stato,Dati,DataAvvio,RiferimentoBanca,Motivo) VALUES ('" & key & "','" & Guid.NewGuid().ToString("N") & "'," & company & "," & customer & "," & customer & ",'" & shop &
            "',12.34,'242','" & state & "','-',NOW() - INTERVAL " & minutes & " MINUTE,NULLIF('" & bank & "',''),NULLIF('" & mark & "',''))")
        Return Sql("SELECT Id FROM bancasella_checkout_tentativi WHERE Chiave='" & key & "'")
    End Function

    Private Function Ref(ByVal id As String) As String
        Return BancaSellaPayFirst.ShopTransactionId(Long.Parse(id), Sql("SELECT Chiave FROM bancasella_checkout_tentativi WHERE Id=" & id))
    End Function

    Private Function State(ByVal id As String) As String
        Return Sql("SELECT CONCAT(Stato,'/',COALESCE(Motivo,'')) FROM bancasella_checkout_tentativi WHERE Id=" & id)
    End Function

    Private onAsk As Action
    Private onSend As Action

    ' Un giro del controllo. hours sposta l'orologio dell'applicazione (freno di un giorno), non l'eta dei tentativi.
    Private Function Run(Optional ByVal hours As Integer = 0, Optional ByVal company As Integer = 1, Optional ByVal withBank As Boolean = True) As Integer
        Dim before As Integer = mails.Count
        asked.Clear()
        Dim ask As Func(Of String, String, CardBankAnswer) =
            Function(shop, reference)
                asked.Add(reference)
                If onAsk IsNot Nothing Then onAsk()
                Dim text As String = Nothing
                If shop = "KSOFF" OrElse (answers.TryGetValue(reference, text) AndAlso text = "OFF") Then Return New CardBankAnswer() With {.Kind = CardBankAnswerKind.Unreachable, .Code = "Timeout"}
                If text Is Nothing Then text = Answer(reference, "KO", "", "", If(shop = "KSNO", "1142", "2011"))
                Return BancaSellaStatusQuery.Interpret(text, reference)
            End Function
        KeepStoreStalledPayments.Run(cs, company,
            Function(subject, lines)
                mails.Add(String.Join(vbLf, lines))
                If onSend IsNot Nothing Then onSend()
                Return mailOk
            End Function, Function(x) Nothing, Function(c) Nothing, start.AddHours(hours), If(withBank, ask, Nothing))
        Return mails.Count - before
    End Function

    Private Function Last() As String
        Return mails(mails.Count - 1)
    End Function

    ' In una istruzione sola, per non aprire un collegamento per riga.
    Private Sub Many(ByVal count As Integer, ByVal minutes As Integer, ByVal shop As String, ByVal old As Boolean)
        Dim rows As New List(Of String)()
        For i As Integer = 1 To count
            customer += 1
            rows.Add("('" & If(old, Guid.NewGuid().ToString("N"), BancaSellaPayFirst.NewKey()) & "','" & Guid.NewGuid().ToString("N") & "',1," & customer & "," & customer & ",'" & shop & "',12.34,'242','AVVIATO','-',NOW() - INTERVAL " & minutes & " MINUTE)")
        Next
        Sql("INSERT INTO bancasella_checkout_tentativi (Chiave,RequestId,AziendeId,LoginId,UtentiId,ShopLogin,Importo,Valuta,Stato,Dati,DataAvvio) VALUES " & String.Join(",", rows.ToArray()))
    End Sub

    Private Sub Clear()
        Sql("DELETE FROM bancasella_checkout_tentativi")
        answers.Clear()
        mails.Clear()
    End Sub

    Private Sub Rounds()
        Dim a As String = Row(20), young As String = Row(5), b As String = Row(20, company:=2, shop:="KSALTRO")
        answers(Ref(a)) = Answer(Ref(a)) : answers(Ref(b)) = Answer(Ref(b))
        Dim n As Integer = Run()
        Check("G01 incasso certo registrato, e l'ordine parte", State(a).StartsWith("SENZA_ORDINE/") AndAlso Sql("SELECT CONCAT(CodiceAutorizzazione,RiferimentoBanca) FROM bancasella_checkout_tentativi WHERE Id=" & a) = "AUTH01900" AndAlso Sql("SELECT COUNT(*) FROM bancasella_log WHERE Log LIKE 'Pagamento trovato%" & Ref(a) & "%'") = "1")
        Check("G02 troppo recente o di un'altra azienda: nessuna domanda", asked.Count = 1 AndAlso asked(0) = Ref(a) AndAlso State(young) = "AVVIATO/" AndAlso State(b) = "AVVIATO/")
        ' La notifica della banca arriva dopo.
        Dim late As New BancaSellaDecrypted() With {.TransactionResult = "OK", .ShopTransactionId = Ref(a), .BankTransactionId = "900", .AuthorizationCode = "altro", .Currency = "242", .Amount = "12.34", .CustomInfo = BancaSellaPayFirst.BuildCustomInfo(Sql("SELECT Chiave FROM bancasella_checkout_tentativi WHERE Id=" & a), "x")}
        Check("G03 la notifica arrivata dopo non e un secondo incasso", Not BancaSellaPayFirst.ProcessBankResult(cs, "KSTEST", late).SecondCharge)
        Clear()

        ' Solo cio che torna esatto registra il pagamento.
        Dim wrong As New List(Of String)(), texts As String() = {Ev("AUT", "12.35") & Ev("MOV", "12.35"), Ev("AUT", "12.34", DateTime.Now.AddDays(-9).ToString("dd/MM/yy HH:mm:ss", CultureInfo.InvariantCulture)) & Ev("MOV", "12.34"), Nothing, Ev("AUT", "12.34") & Ev("MOV", "12.34") & Ev("CAN", "12.34")}
        For i As Integer = 0 To 3
            wrong.Add(Row(130))
            answers(Ref(wrong(i))) = Answer(Ref(wrong(i)), events:=texts(i), currency:=If(i = 2, "840", "242"))
        Next
        Dim alien As String = Row(130, shop:="KSALTRO")
        answers(Ref(alien)) = Answer(Ref(alien))
        n = Run(100)
        Check("G04 importo, data, valuta, annullo, negozio di un'altra azienda: nessun pagamento, tutti segnalati", n = 1 AndAlso Last().Split(ChrW(10)).Length = 7 AndAlso Last().Contains("PAGATO, ma i dati") AndAlso Last().Contains("annullato o rimborsato") AndAlso
              wrong.TrueForAll(Function(id) State(id) = "AVVIATO/AVVISATO") AndAlso State(alien) = "AVVIATO/AVVISATO")
        Clear()

        ' Non trovato: di solito una rinuncia. Si aspetta l'ultima domanda e si dice in una riga sola.
        Dim early As String = Row(130), old As String = Row(25 * 60)
        n = Run(200)
        Check("G05 non trovato: si dice dopo 24 ore, in una riga", n = 1 AndAlso Last().Contains("non trova nessun pagamento") AndAlso Last().Contains(Ref(old)) AndAlso Not Last().Contains(Ref(early)) AndAlso State(early) = "AVVIATO/" AndAlso State(old) = "AVVIATO/AVVISATO")
        Run(200)
        Check("G06 la stessa domanda non si ripete", asked.Count = 0)
        Sql("UPDATE bancasella_checkout_tentativi SET DataAvvio=NOW() - INTERVAL 25 HOUR WHERE Id=" & early)
        answers(Ref(early)) = Answer(Ref(early))
        Run(201)
        Check("G07 l'ultima domanda trova ancora un pagamento", State(early).StartsWith("SENZA_ORDINE/"))
        Clear()

        ' Autorizzato e non incassato: denaro del cliente, si dice subito anche se l'e-mail del giorno e gia partita.
        Dim held As String = Row(130)
        answers(Ref(held)) = Answer(Ref(held), state:="AUT", events:=Ev("AUT", "12.34"))
        Check("G08 autorizzato: nessun ordine, avviso senza aspettare un giorno", Run(202) = 1 AndAlso Last().Contains("AUTORIZZATO ma non ancora incassato") AndAlso State(held) = "AVVIATO/AVVISATO")
        Clear()

        ' Gia segnalato, in segnalazione o troppo vecchio: il sito non chiede e non crea ordini.
        Dim told As String = Row(130, mark:="AVVISATO"), ancient As String = Row(49 * 60)
        answers(Ref(told)) = Answer(Ref(told)) : answers(Ref(ancient)) = Answer(Ref(ancient))
        n = Run(300)
        Check("G09 segnalato o oltre 48 ore: nessuna domanda", asked.Count = 0 AndAlso State(told) = "AVVIATO/AVVISATO" AndAlso State(ancient) = "AVVIATO/AVVISATO" AndAlso n = 1)
        Dim good As CardBankAnswer = BancaSellaStatusQuery.Interpret(Answer(Ref(told)), Ref(told))
        Check("G10 il controllo si rifa sotto il blocco della riga", BancaSellaPayFirst.ProcessBankAnswer(cs, 1, Long.Parse(told), good) Is Nothing AndAlso State(told) = "AVVIATO/AVVISATO")
        Dim stale As String = Row(49 * 60)
        Check("G11 oltre 48 ore nemmeno con una risposta buona", BancaSellaPayFirst.ProcessBankAnswer(cs, 1, Long.Parse(stale), BancaSellaStatusQuery.Interpret(Answer(Ref(stale)), Ref(stale))) Is Nothing AndAlso State(stale) = "AVVIATO/")
        Dim mine As String = Row(20)
        Dim exact As CardBankAnswer = BancaSellaStatusQuery.Interpret(Answer(Ref(mine)), Ref(mine))
        Check("G12 mai per un'altra azienda", BancaSellaPayFirst.ProcessBankAnswer(cs, 2, Long.Parse(mine), exact) Is Nothing AndAlso State(mine) = "AVVIATO/")
        Clear()

        ' Carta rifiutata: la banca conferma lo stesso rifiuto = silenzio; altrimenti si guarda.
        Dim same As String = Row(130, "KO", bank:="71"), other As String = Row(130, "KO", bank:="72"), paid As String = Row(130, "KO", bank:="73"), final As String = Row(25 * 60, "KO", bank:="74")
        answers(Ref(same)) = Answer(Ref(same), "KO", "AUT", "", "74", "71") : answers(Ref(other)) = Answer(Ref(other), "KO", "AUT", "", "74", "99")
        answers(Ref(paid)) = Answer(Ref(paid)) : answers(Ref(final)) = Answer(Ref(final), "KO", "AUT", "", "74", "74")
        n = Run(400)
        Check("G13 rifiuto confermato: nessun avviso; un altro rifiuto: avviso; pagato con un'altra carta: registrato", n = 1 AndAlso Last().Split(ChrW(10)).Length = 3 AndAlso Last().Contains(Ref(other)) AndAlso State(same) = "KO/" AndAlso State(other) = "KO/AVVISATO" AndAlso State(paid).StartsWith("SENZA_ORDINE/") AndAlso State(final) = "KO/RIFIUTO_CONFERMATO")
        Dim after As New BancaSellaDecrypted() With {.TransactionResult = "OK", .ShopTransactionId = Ref(other), .BankTransactionId = "901", .AuthorizationCode = "A9", .Currency = "242", .Amount = "12.34", .CustomInfo = BancaSellaPayFirst.BuildCustomInfo(Sql("SELECT Chiave FROM bancasella_checkout_tentativi WHERE Id=" & other), "x")}
        Dim noticed As CardPayFirstResult = BancaSellaPayFirst.ProcessBankResult(cs, "KSTEST", after)
        Check("G14 pagamento dopo un rifiuto segnalato: nessun ordine doppio, avviso", noticed.Outcome = CardPayFirstOutcome.NoOrder AndAlso State(other) = "SENZA_ORDINE/SEGNALATO" AndAlso BancaSellaPayFirstEmail.Explain(noticed).Contains("non inserirlo di nuovo"))
        For Each mark As String In New String() {"AVVISATO", "IN_AVVISO"}
            Dim warned As String = Row(130, mark:=mark)
            after = New BancaSellaDecrypted() With {.TransactionResult = "OK", .ShopTransactionId = Ref(warned), .BankTransactionId = "902", .AuthorizationCode = "A8", .Currency = "242", .Amount = "12.34", .CustomInfo = BancaSellaPayFirst.BuildCustomInfo(Sql("SELECT Chiave FROM bancasella_checkout_tentativi WHERE Id=" & warned), "x")}
            noticed = BancaSellaPayFirst.ProcessBankResult(cs, "KSTEST", after)
            Check("G28 conferma arrivata dopo l'avviso al negozio (" & mark & "): nessun ordine doppio", noticed.Outcome = CardPayFirstOutcome.NoOrder AndAlso noticed.Reason = "SEGNALATO" AndAlso State(warned) = "SENZA_ORDINE/SEGNALATO")
        Next
        Clear()

        ' Servizio negato: tutto come prima, con il motivo, e un giorno di pausa.
        Dim d1 As String = Row(130, shop:="KSNO"), d2 As String = Row(131, shop:="KSNO"), okShop As String = Row(20)
        answers(Ref(okShop)) = Answer(Ref(okShop))
        n = Run(500)
        Check("G15 negozio non autorizzato: una domanda, e-mail di sempre con il codice; l'altro negozio continua", n = 1 AndAlso Last().Contains("codice 1142") AndAlso asked.Count = 2 AndAlso State(d1) = "AVVIATO/AVVISATO" AndAlso State(d2) = "AVVIATO/AVVISATO" AndAlso State(okShop).StartsWith("SENZA_ORDINE/"))
        Dim d3 As String = Row(20, shop:="KSNO")
        Run(510)
        Dim pause As Integer = asked.Count
        Run(525)
        Check("G16 si riprova dopo un giorno", pause = 0 AndAlso asked.Count = 1)
        Clear()

        ' Banca che non risponde: si riprova, non si perde nulla.
        Dim off1 As String = Row(20, shop:="KSOFF"), off2 As String = Row(20, shop:="KSOFF")
        Run(600)
        Dim first As Integer = asked.Count
        Run(600)
        Check("G17 banca spenta: una domanda per giro, poi si riprova", first = 1 AndAlso asked.Count = 1 AndAlso State(off1) = "AVVIATO/" AndAlso State(off2) = "AVVIATO/")
        Clear()

        ' Al massimo cinque per giro, e nessuno resta indietro.
        For i As Integer = 1 To 7
            Row(20)
        Next
        Run(700)
        Dim five As Integer = asked.Count
        Run(700)
        Check("G18 cinque domande per giro, poi le altre", five = 5 AndAlso asked.Count = 2)
        Clear()
        For i As Integer = 1 To 6
            Row(130)
        Next
        For Each id As String In Sql("SELECT GROUP_CONCAT(Id) FROM bancasella_checkout_tentativi").Split(","c)
            answers(Ref(id)) = Answer(Ref(id), "KO", "", "", "9999")
        Next
        n = Run(800)
        Check("G19 chi non e stato ancora chiesto non si segnala", n = 1 AndAlso Last().Split(ChrW(10)).Length = 7 AndAlso Sql("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE COALESCE(Motivo,'')=''") = "1")
        Clear()

        ' Prenotazione prima dell'invio.
        Dim r1 As String = Row(130)
        answers(Ref(r1)) = Answer(Ref(r1), "KO", "", "", "9999")
        Dim during As String = ""
        onSend = Sub() during = State(r1)
        mailOk = False
        Run(900)
        Dim released As String = State(r1)
        mailOk = True
        n = Run(900)
        Check("G20 prenotato mentre si spedisce, libero se l'invio fallisce, poi segnalato", during = "AVVIATO/IN_AVVISO" AndAlso released = "AVVIATO/" AndAlso n = 1 AndAlso State(r1) = "AVVIATO/AVVISATO")
        onSend = Nothing
        Dim halted As String = Row(130, mark:="IN_AVVISO")
        Check("G21 avviso interrotto a meta: si ripete", Run(1000) = 1 AndAlso Last().Contains(Ref(halted)) AndAlso State(halted) = "AVVIATO/AVVISATO")
        Clear()

        ' La notifica arriva mentre si chiede.
        Dim race As String = Row(20)
        answers(Ref(race)) = Answer(Ref(race))
        onAsk = Sub() Sql("UPDATE bancasella_checkout_tentativi SET Stato='CREATO', DocumentiId=5, CodiceAutorizzazione='AUTH01' WHERE Id=" & race)
        Run(1100)
        onAsk = Nothing
        Check("G22 ordine creato mentre si chiede: non si tocca", State(race) = "CREATO/")
        Clear()

        Dim plain As String = Row(130), ko As String = Row(130, "KO")
        Check("G23 senza il servizio tutto come prima", Run(1200, withBank:=False) = 1 AndAlso Last().Contains(Ref(plain)) AndAlso Not Last().Contains(Ref(ko)))
        Clear()

        Dim again As String = Row(10, mark:="AVVISATO")
        Dim draft As New CheckoutDraftState() With {.Version = 1, .DatabaseScopeKey = "x", .CompanyId = 1, .LoginId = CLng(Sql("SELECT LoginId FROM bancasella_checkout_tentativi WHERE Id=" & again)), .UtentiId = 1, .Total = 12.34D, .RequestId = Sql("SELECT RequestId FROM bancasella_checkout_tentativi WHERE Id=" & again)}
        draft.Fingerprint = CheckoutDraftService.ComputeFingerprint(draft)
        Dim fresh As CardPayFirstAttempt = BancaSellaPayFirst.StartOrReuse(cs, draft, "KSTEST")
        Check("G24 un tentativo segnalato non si riusa; quello nuovo si", fresh.Id.ToString() <> again AndAlso BancaSellaPayFirst.StartOrReuse(cs, draft, "KSTEST").Id = fresh.Id)
        Check("G25 riferimento diverso in ogni installazione", Ref(again).StartsWith("PF" & again & "X") AndAlso Ref(again).Length = 15 + again.Length AndAlso BancaSellaPayFirst.ShopTransactionId(7, BancaSellaPayFirst.NewKey()) <> BancaSellaPayFirst.ShopTransactionId(7, BancaSellaPayFirst.NewKey()))
        Clear()

        ' Partito prima di questo lavoro: nessuna domanda, nell'e-mail il riferimento che la banca conosce.
        Dim older As String = Row(130, old:=True)
        n = Run(1300)
        Check("G26 tentativo partito con il riferimento vecchio: nessuna domanda, avviso con quello", n = 1 AndAlso asked.Count = 0 AndAlso Last().Contains("PF" & older & " (nessun ordine)"))
        Clear()

        Dim last1 As String = Row(20)
        Many(205, 20, "KSNO", False)
        answers(Ref(last1)) = Answer(Ref(last1))
        Run(1400)
        Check("G27 oltre 200 tentativi: si arriva anche al piu vecchio", asked.Contains(Ref(last1)) AndAlso State(last1) <> "AVVIATO/")
        Clear()

        ' Il denaro da sistemare e il piu vecchio, dietro 205 tentativi da segnalare anche loro.
        Dim urgent As String = Row(130, "KO", bank:="81")
        answers(Ref(urgent)) = Answer(Ref(urgent), "OK", "AUT")
        Many(205, 130, "KSTEST", True)
        n = Run(1500)
        Check("G29 oltre 200 da segnalare: il denaro da sistemare e nel primo avviso", n = 1 AndAlso Last().Contains(Ref(urgent)) AndAlso State(urgent) = "KO/AVVISATO" AndAlso Sql("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE Motivo='AVVISATO'") = "200")
        Run(1530)
        Check("G30 gli altri nell'avviso dopo", Sql("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE Motivo='AVVISATO'") = "206")
    End Sub

    Function Main(ByVal args As String()) As Integer
        Try
            Answers1()
            Connection1()
            cs = "Server=.;Protocol=pipe;Pipe Name=" & args(0) & ";User Id=ks_prova;Database=" & args(1) & ";SslMode=None;Connection Timeout=60"
            Rounds()
        Catch ex As Exception
            Check("Z00 eccezione " & ex.ToString().Replace(vbCr, " ").Replace(vbLf, " "), False)
        End Try
        Console.WriteLine("RESULT CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function
End Module
