Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Threading
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-BancaSellaPayFirst.ps1: compilato con tutto App_Code. Prima le regole pure, poi (argomento "lab") il percorso vero sul LAB
' locale con la banca simulata: tentativo, conferma, ordine creato dalla routine reale, casi senza ordine. Tutto cio che crea lo cancella alla fine.
' Utente e segreto del LAB arrivano dall'ambiente del processo e non vengono mai stampati.
Module BancaSellaPayFirstHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const ShopLogin As String = "KSLABPF"
    Private total As Integer = 0
    Private failed As Integer = 0

    Private Sub Check(ByVal name As String, ByVal ok As Boolean)
        total += 1
        If Not ok Then
            failed += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Bank(ByVal attempt As CardPayFirstAttempt, ByVal outcome As String, Optional ByVal amount As String = Nothing,
                          Optional ByVal code As String = "AUTH01", Optional ByVal currency As String = "242", Optional ByVal reference As String = Nothing) As BancaSellaDecrypted
        Return New BancaSellaDecrypted() With {
            .TransactionResult = outcome,
            .ShopTransactionId = If(reference, BancaSellaPayFirst.ShopTransactionId(attempt.Id, attempt.Key)),
            .BankTransactionId = If(code = "AUTH02", "78", "77"),
            .AuthorizationCode = code,
            .Currency = currency,
            .Amount = If(amount, attempt.Amount.ToString("0.00", CultureInfo.InvariantCulture)),
            .CustomInfo = BancaSellaPayFirst.BuildCustomInfo(attempt.Key, "www.example.test")
        }
    End Function

    Private Function Draft(ByVal companyId As Integer, ByVal loginId As Long, ByVal utentiId As Long) As CheckoutDraftState
        Dim d As New CheckoutDraftState() With {
            .Version = CheckoutDraftService.CurrentVersion, .IssuedUtc = DateTime.UtcNow, .ExpiresUtc = DateTime.UtcNow.AddMinutes(30),
            .DatabaseScopeKey = "kslabpf", .CompanyId = companyId, .LoginId = loginId, .UtentiId = utentiId,
            .TipoDocumentiId = 4, .PaymentOnline = 3, .ConfirmBeforePayment = 0, .AllowLaterPayment = 1, .SendEmailBeforePayment = 1,
            .Notes = "Citofono ""B""" & vbCrLf & "perch" & ChrW(233) & " <si> & no", .CouponCode = "", .CouponDescription = "",
            .CarrierVat = 22D, .RequestId = OrderDurableIdempotencyService.CreateRequestId(),
            .ShippingCost = 7.5D, .Total = 19.71D}
        d.PayloadFingerprint = OrderDurableIdempotencyService.ComputePayloadFingerprint("kslabpf", d.RequestId)
        d.CartFingerprint = d.PayloadFingerprint
        d.Fingerprint = CheckoutDraftService.ComputeFingerprint(d)
        Return d
    End Function

    Private Sub Rules()
        Dim a As New CardPayFirstAttempt() With {.Id = 12, .Key = BancaSellaPayFirst.NewKey(), .ShopLogin = "SHOP1", .Amount = 57.9D, .Currency = "242", .State = BancaSellaPayFirst.StateStarted}
        Dim judge As Func(Of BancaSellaDecrypted, String, Boolean, CardPayFirstVerdict) =
            Function(f As BancaSellaDecrypted, login As String, ofCompany As Boolean) BancaSellaPayFirst.Judge(f, a, login, ofCompany)
        Check("R01 OK esatto", judge(Bank(a, "OK"), "SHOP1", True) = CardPayFirstVerdict.Paid)
        Check("R02 negozio di un'altra azienda", judge(Bank(a, "OK"), "SHOP1", False) = CardPayFirstVerdict.Reject)
        Check("R03 negozio diverso dal tentativo", judge(Bank(a, "OK"), "SHOP2", True) = CardPayFirstVerdict.Reject)
        Check("R04 riferimento di un altro tentativo", judge(Bank(a, "OK", reference:="PF13"), "SHOP1", True) = CardPayFirstVerdict.Reject)
        Check("R05 importo diverso", judge(Bank(a, "OK", amount:="57.89"), "SHOP1", True) = CardPayFirstVerdict.Mismatch)
        Check("R06 valuta diversa", judge(Bank(a, "OK", currency:="840"), "SHOP1", True) = CardPayFirstVerdict.Mismatch)
        Check("R07 importo illeggibile", judge(Bank(a, "OK", amount:=""), "SHOP1", True) = CardPayFirstVerdict.Mismatch)
        Check("R08 senza codice di autorizzazione", judge(Bank(a, "OK", code:=""), "SHOP1", True) = CardPayFirstVerdict.Ignore)
        Check("R09 in sospeso", judge(Bank(a, "XX"), "SHOP1", True) = CardPayFirstVerdict.Ignore)
        Check("R10 negato", judge(Bank(a, "KO"), "SHOP1", True) = CardPayFirstVerdict.Refuse)
        a.State = BancaSellaPayFirst.StateRefused
        Check("R11 OK dopo un KO", judge(Bank(a, "OK"), "SHOP1", True) = CardPayFirstVerdict.Paid)
        a.State = BancaSellaPayFirst.StateOrdered : a.AuthorizationCode = "AUTH01"
        Check("R12 KO dopo l'ordine", judge(Bank(a, "KO"), "SHOP1", True) = CardPayFirstVerdict.Ignore)
        Check("R13 OK ripetuto", judge(Bank(a, "OK"), "SHOP1", True) = CardPayFirstVerdict.Repeat)
        Check("R14 secondo incasso", judge(Bank(a, "OK", code:="AUTH02"), "SHOP1", True) = CardPayFirstVerdict.SecondCharge)
        a.BankReference = "77"
        Check("R15 stessa operazione della banca: mai un secondo incasso", judge(Bank(a, "OK", code:="auth-1"), "SHOP1", True) = CardPayFirstVerdict.Repeat AndAlso judge(Bank(a, "OK", code:="AUTH02"), "SHOP1", True) = CardPayFirstVerdict.SecondCharge)
        a.State = BancaSellaPayFirst.StateStarted
        Dim older As New CardPayFirstAttempt() With {.Id = 12, .Key = Guid.NewGuid().ToString("N"), .ShopLogin = "SHOP1", .Amount = 57.9D, .Currency = "242", .State = BancaSellaPayFirst.StateStarted}
        Check("R16 un pagamento gia partito tiene il riferimento vecchio, uno nuovo non lo accetta", judge(Bank(a, "OK", reference:="PF12"), "SHOP1", True) = CardPayFirstVerdict.Reject AndAlso
              BancaSellaPayFirst.ShopTransactionId(12, older.Key) = "PF12" AndAlso BancaSellaPayFirst.Judge(Bank(older, "OK", reference:="PF12"), older, "SHOP1", True) = CardPayFirstVerdict.Paid)

        Dim key As String = Nothing
        Dim site As String = Nothing
        Check("R20 informazioni rilette", BancaSellaPayFirst.TryParseCustomInfo(BancaSellaPayFirst.BuildCustomInfo(a.Key, "www.example.test"), key, site) AndAlso key = a.Key AndAlso site = "www.example.test")
        Check("R21 avvio di sempre non riconosciuto", Not BancaSellaPayFirst.TryParseCustomInfo("iddocumento=5*P1*sito=x*P1*tentativo=3", key, site))
        Check("R22 chiave non valida", Not BancaSellaPayFirst.TryParseCustomInfo("tentativopf=12", key, site))

        Dim d As CheckoutDraftState = Draft(1, 2, 3)
        Dim text As String = BancaSellaPayFirst.SerializeDraft(d)
        Dim back As CheckoutDraftState = BancaSellaPayFirst.DeserializeDraft(text)
        Check("R30 bozza riletta identica", back IsNot Nothing AndAlso back.Notes = d.Notes AndAlso back.Total = d.Total AndAlso back.IssuedUtc.Ticks = d.IssuedUtc.Ticks)
        Check("R31 bozza alterata rifiutata", BancaSellaPayFirst.DeserializeDraft(text.Replace("<Total>19.71</Total>", "<Total>1.71</Total>")) Is Nothing AndAlso text.Contains("<Total>19.71</Total>"))
        Check("R32 testo estraneo rifiutato", BancaSellaPayFirst.DeserializeDraft("<x/>") Is Nothing)
    End Sub

    ' ---------------------------------------------------------------- LAB

    Private cs As String
    Private companyId As Integer = 1
    Private loginId As Long
    Private utentiId As Long
    Private paymentId As Integer
    Private carrierId As Integer
    Private articleId As Integer
    Private documentsBefore As Long
    Private reservedBefore As String = "0"
    Private ReadOnly createdRequests As New List(Of String)()

    Private Function Scalar(ByVal sql As String) As String
        Using connection As New MySqlConnection(cs)
            connection.Open()
            Using command As New MySqlCommand(sql, connection)
                Dim value As Object = command.ExecuteScalar()
                If value Is Nothing OrElse Convert.IsDBNull(value) Then Return String.Empty
                Return Convert.ToString(value, CultureInfo.InvariantCulture)
            End Using
        End Using
    End Function

    Private Function Num(ByVal sql As String) As Long
        Dim text As String = Scalar(sql)
        Return If(text.Length = 0, 0L, Convert.ToInt64(Decimal.Parse(text, CultureInfo.InvariantCulture)))
    End Function

    Private Sub Exec(ByVal sql As String)
        Using connection As New MySqlConnection(cs)
            connection.Open()
            Using command As New MySqlCommand(sql, connection)
                command.ExecuteNonQuery()
            End Using
        End Using
    End Sub

    Private Function Documents() As Long
        Return Num("SELECT COUNT(*) FROM documenti WHERE id>" & documentsBefore.ToString(CultureInfo.InvariantCulture))
    End Function

    Private Function CartRows() As Long
        Return Num("SELECT COUNT(*) FROM carrello WHERE LoginId=" & loginId.ToString(CultureInfo.InvariantCulture))
    End Function

    Private Function Reserved() As String
        Return Scalar("SELECT Impegnata FROM articoli_giacenze WHERE MagazziniId=1 AND ArticoliId=" & articleId.ToString(CultureInfo.InvariantCulture) & " AND TCId=-1")
    End Function

    ' Carrello nuovo e bozza con impronta e totale calcolati come fa il sito.
    Private Function NewDraft(Optional ByVal totalOffset As Decimal = 0D) As CheckoutDraftState
        Exec("DELETE FROM carrello WHERE LoginId=" & loginId.ToString(CultureInfo.InvariantCulture))
        Exec("INSERT INTO carrello(LoginId,ArticoliId,TCId,Codice,Descrizione1,Qnt,NListino,Prezzo,PrezzoIvato,IdIvaRC,ValoreIvaRC,DescrizioneIvaRC,idEsenzioneIva,ValoreEsenzioneIva,DescrizioneEsenzioneIva) VALUES(" &
             loginId.ToString(CultureInfo.InvariantCulture) & "," & articleId.ToString(CultureInfo.InvariantCulture) & ",-1,'KS-LAB-PF','KS PAYFIRST',1,1,10,12.2,-1,-1,'KS',-1,-1,'KS')")
        Dim d As CheckoutDraftState = Draft(companyId, loginId, utentiId)
        d.PaymentMethodId = paymentId
        d.DeliveryMethodId = carrierId
        Using connection As New MySqlConnection(cs)
            connection.Open()
            Using transaction As MySqlTransaction = connection.BeginTransaction()
                d.CartFingerprint = OrderDurableIdempotencyService.ComputeCartFingerprint(connection, transaction, loginId, True)
                Dim totals As CartTotalsResult = Nothing
                Dim input As CartTotalsInput = CartTotalsInput.ForOrder(loginId, 0D, d.ShippingCost, 0D, 0D, 0, d.CarrierVat, 0D, 0D, False)
                If Not CartTotalsService.TryCompute(connection, transaction, input, totals, Nothing) Then Throw New InvalidOperationException("totali non disponibili")
                d.Total = totals.Totale + totalOffset
                transaction.Rollback()
            End Using
        End Using
        d.Fingerprint = CheckoutDraftService.ComputeFingerprint(d)
        createdRequests.Add(d.RequestId)
        Return d
    End Function

    Private Function Attempt(Optional ByVal totalOffset As Decimal = 0D) As CardPayFirstAttempt
        Return BancaSellaPayFirst.StartOrReuse(cs, NewDraft(totalOffset), ShopLogin)
    End Function

    Private Function Confirm(ByVal a As CardPayFirstAttempt, ByVal outcome As String, Optional ByVal amount As String = Nothing, Optional ByVal code As String = "AUTH01") As CardPayFirstResult
        Return BancaSellaPayFirst.ProcessBankResult(cs, ShopLogin, Bank(a, outcome, amount, code))
    End Function

    Private Function Found(ByVal a As CardPayFirstAttempt) As CardBankAnswer
        Return New CardBankAnswer() With {.Kind = CardBankAnswerKind.Paid, .Reference = BancaSellaPayFirst.ShopTransactionId(a.Id, a.Key), .BankTransactionId = "77",
            .AuthorizationCode = "AUTH01", .Currency = "242", .Amount = a.Amount, .AuthorizedAt = DateTime.Now}
    End Function

    Private Function StateOf(ByVal a As CardPayFirstAttempt) As String
        Return Scalar("SELECT CONCAT(Stato,'/',COALESCE(Motivo,'')) FROM bancasella_checkout_tentativi WHERE Id=" & a.Id.ToString(CultureInfo.InvariantCulture))
    End Function

    Private Sub Lab()
        If Num("SELECT (@@server_uuid='" & LabUuid & "' AND @@port=13317)") <> 1 Then Throw New InvalidOperationException("LAB_IDENTITY")
        Dim login As String = Scalar("SELECT CONCAT(v.id,'|',v.utentiid) FROM vlogin v WHERE v.AziendeID=1 AND v.listino>0 AND v.utentiid>0 AND NOT EXISTS (SELECT 1 FROM carrello c WHERE c.LoginId=v.id) ORDER BY v.id DESC LIMIT 1")
        loginId = Long.Parse(login.Split("|"c)(0), CultureInfo.InvariantCulture)
        utentiId = Long.Parse(login.Split("|"c)(1), CultureInfo.InvariantCulture)
        paymentId = CInt(Num("SELECT id FROM pagamentitipo WHERE AziendeID=1 AND OnLine=3 ORDER BY id LIMIT 1"))
        carrierId = CInt(Num("SELECT p.VettoriId FROM documenti d INNER JOIN documentipie p ON p.DocumentiId=d.id WHERE d.AziendeId=1 AND d.TipoDocumentiId=4 AND p.VettoriId>0 ORDER BY d.id DESC LIMIT 1"))
        articleId = CInt(Num("SELECT g.ArticoliId FROM articoli_giacenze g INNER JOIN articoli a ON a.id=g.ArticoliId WHERE g.MagazziniId=1 AND g.TCId=-1 AND g.Giacenza-g.Impegnata>=20 ORDER BY g.ArticoliId LIMIT 1"))
        If loginId <= 0 OrElse paymentId <= 0 OrElse carrierId <= 0 OrElse articleId <= 0 Then Throw New InvalidOperationException("LAB_FIXTURE")
        If Num("SELECT COUNT(*) FROM bancasella_checkout_tentativi WHERE LoginId=" & loginId.ToString(CultureInfo.InvariantCulture)) > 0 OrElse
           Num("SELECT COUNT(*) FROM bancasella_impostazioni_azienda WHERE shopLogin='" & ShopLogin & "'") > 0 Then Throw New InvalidOperationException("LAB_RESIDUI")
        documentsBefore = Num("SELECT MAX(id) FROM documenti")
        reservedBefore = Reserved()
        Try
            Exec("INSERT INTO bancasella_impostazioni_azienda (AziendeId,PagamentiTipoId,shopLogin,Attivo) VALUES (1,0,'" & ShopLogin & "',0)")
            Scenarios()
        Finally
            Cleanup()
        End Try
        Check("L99 LAB ripulito", Documents() = 0 AndAlso CartRows() = 0 AndAlso Reserved() = reservedBefore)
    End Sub

    Private Sub Scenarios()
        ' S1: la sola notifica, senza che il cliente torni.
        Dim d As CheckoutDraftState = NewDraft()
        Dim a As CardPayFirstAttempt = BancaSellaPayFirst.StartOrReuse(cs, d, ShopLogin)
        Check("L01 tentativo salvato, nessun documento", a IsNot Nothing AndAlso a.State = "AVVIATO" AndAlso Documents() = 0 AndAlso CartRows() = 1)
        Check("L02 doppio clic: stesso tentativo", BancaSellaPayFirst.StartOrReuse(cs, d, ShopLogin).Id = a.Id)
        Dim r As CardPayFirstResult = Confirm(a, "OK")
        Dim doc As String = r.DocumentId.ToString(CultureInfo.InvariantCulture)
        Check("L03 ordine creato dalla notifica", r.Outcome = CardPayFirstOutcome.Created AndAlso Documents() = 1 AndAlso CartRows() = 0 AndAlso r.DocumentNumber > 0)
        Check("L04 documento pagato, del sito, con l'importo pagato", Scalar("SELECT CONCAT(d.Pagato,'|',d.StatoPagamentoWeb,'|',d.OrigineOrdine,'|',d.UtentiId,'|',d.AziendeId) FROM documenti d WHERE d.id=" & doc) = "1|2|WEB|" & utentiId.ToString(CultureInfo.InvariantCulture) & "|1" AndAlso
              Decimal.Round(Decimal.Parse(Scalar("SELECT TotaleDocumento FROM documentipie WHERE DocumentiId=" & doc), CultureInfo.InvariantCulture), 2) = a.Amount)
        Check("L05 riga E-Pay, spunte, porto", Num("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=" & doc & " AND codiceAutorizzazione='AUTH01' AND numeroDocumento LIKE '%/%'") = 1 AndAlso
              Num("SELECT COUNT(*) FROM documentiplus WHERE DocumentiId=" & doc & " AND (Assicurazione<>1 OR Spedizione<>1 OR Pagamento<>1)") = 0 AndAlso
              Num("SELECT CausaliPortoId FROM documentipie WHERE DocumentiId=" & doc) = 2)
        Check("L06 richiesta del checkout conclusa", Num("SELECT COUNT(*) FROM ordini_web_idempotenza WHERE RequestId='" & d.RequestId & "' AND DocumentiId=" & doc & " AND DocumentoMemorizzato=" & r.DocumentNumber.ToString(CultureInfo.InvariantCulture)) = 1 AndAlso StateOf(a) = "CREATO/")
        r = Confirm(a, "OK")
        Check("L07 notifica ripetuta: un solo ordine", r.Outcome = CardPayFirstOutcome.AlreadyCreated AndAlso r.DocumentId.ToString(CultureInfo.InvariantCulture) = doc AndAlso Not r.SecondCharge AndAlso Documents() = 1)
        r = Confirm(a, "KO", code:="")
        Check("L08 KO tardivo non disfa l'ordine", r.Outcome = CardPayFirstOutcome.AlreadyCreated AndAlso StateOf(a) = "CREATO/")
        r = Confirm(a, "OK", code:="AUTH02")
        Check("L09 secondo incasso segnalato", r.SecondCharge AndAlso Documents() = 1 AndAlso Num("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=" & doc) = 2)

        ' S2: notifica e ritorno nello stesso momento.
        a = Attempt()
        Dim before As Long = Documents()
        Dim outcomes As New List(Of CardPayFirstOutcome)()
        Dim workers As New List(Of Thread)()
        For i As Integer = 1 To 4
            Dim worker As New Thread(Sub()
                                         Dim x As CardPayFirstResult
                                         Try
                                             x = Confirm(a, "OK")
                                         Catch
                                             x = New CardPayFirstResult() With {.Outcome = CardPayFirstOutcome.Rejected}
                                         End Try
                                         SyncLock outcomes
                                             outcomes.Add(x.Outcome)
                                         End SyncLock
                                     End Sub)
            workers.Add(worker)
            worker.Start()
        Next
        For Each worker As Thread In workers
            worker.Join()
        Next
        Check("L10 quattro conferme insieme: un solo ordine", Documents() = before + 1 AndAlso
              outcomes.FindAll(Function(o) o = CardPayFirstOutcome.Created).Count = 1 AndAlso outcomes.FindAll(Function(o) o = CardPayFirstOutcome.AlreadyCreated).Count = 3)

        ' S3: pagamento negato, poi riuscito.
        before = Documents()
        a = Attempt()
        r = Confirm(a, "KO", code:="")
        Check("L11 negato: nessun ordine, merce nel carrello", r.Outcome = CardPayFirstOutcome.Refused AndAlso Documents() = before AndAlso CartRows() = 1)
        r = Confirm(a, "XX", code:="")
        Check("L12 in sospeso dopo il no: resta negato", r.Outcome = CardPayFirstOutcome.Refused)
        r = Confirm(a, "OK")
        Check("L13 riuscito al secondo tentativo sulla pagina della banca", r.Outcome = CardPayFirstOutcome.Created AndAlso Documents() = before + 1)

        ' S4: importo diverso.
        before = Documents()
        a = Attempt()
        r = Confirm(a, "OK", amount:="0.01")
        Check("L14 importo diverso: nessun ordine", r.Outcome = CardPayFirstOutcome.NoOrder AndAlso r.Reason = "IMPORTO" AndAlso Documents() = before AndAlso CartRows() = 1 AndAlso StateOf(a) = "SENZA_ORDINE/IMPORTO")
        r = Confirm(a, "OK")
        Check("L15 ripetuto dopo lo scarto: nessun ordine", r.Outcome = CardPayFirstOutcome.NoOrder AndAlso Documents() = before)

        ' S5: carrello cambiato mentre pagava.
        a = Attempt()
        Exec("UPDATE carrello SET Qnt=2 WHERE LoginId=" & loginId.ToString(CultureInfo.InvariantCulture))
        r = Confirm(a, "OK")
        Check("L16 carrello cambiato: nessun ordine, pagamento registrato", r.Outcome = CardPayFirstOutcome.NoOrder AndAlso Documents() = before AndAlso CartRows() = 1 AndAlso
              StateOf(a) = "SENZA_ORDINE/CARRELLO" AndAlso Scalar("SELECT CodiceAutorizzazione FROM bancasella_checkout_tentativi WHERE Id=" & a.Id.ToString(CultureInfo.InvariantCulture)) = "AUTH01")

        ' S6: totale dell'ordine diverso dal pagato: tutto annullato.
        Dim reservedNow As String = Reserved()
        a = Attempt(1D)
        r = Confirm(a, "OK")
        Check("L17 totale diverso: annullato senza tracce", r.Outcome = CardPayFirstOutcome.NoOrder AndAlso r.Reason = "TOTALE" AndAlso Documents() = before AndAlso CartRows() = 1 AndAlso Reserved() = reservedNow)

        ' S7: merce finita mentre pagava.
        a = Attempt()
        Dim article As String = articleId.ToString(CultureInfo.InvariantCulture)
        Exec("UPDATE articoli_giacenze SET Impegnata=Giacenza WHERE MagazziniId=1 AND ArticoliId=" & article & " AND TCId=-1")
        r = Confirm(a, "OK")
        Exec("UPDATE articoli_giacenze SET Impegnata=" & reservedNow & " WHERE MagazziniId=1 AND ArticoliId=" & article & " AND TCId=-1")
        Check("L18 merce finita: nessun ordine", r.Outcome = CardPayFirstOutcome.NoOrder AndAlso r.Reason = "GIACENZA" AndAlso Documents() = before AndAlso CartRows() = 1)

        ' S8: pagamento registrato e ordine non ancora fatto (errore temporaneo): si riprende dopo cinque minuti.
        a = Attempt()
        Dim id As String = a.Id.ToString(CultureInfo.InvariantCulture)
        Exec("UPDATE bancasella_checkout_tentativi SET Stato='PAGATO', CodiceAutorizzazione='AUTH01', DataPagamento=NOW() WHERE Id=" & id)
        Check("L19 pagamento in attesa visto", BancaSellaPayFirst.HasPendingPayment(cs, 1, loginId) AndAlso Not BancaSellaPayFirst.HasPendingPayment(cs, 2, loginId))
        Check("L20 troppo recente: non si riprova", BancaSellaPayFirst.Sweep(cs, 1).FindAll(Function(x) x.AttemptId = a.Id).Count = 0 AndAlso Documents() = before)
        Exec("UPDATE bancasella_checkout_tentativi SET DataPagamento=DATE_SUB(NOW(), INTERVAL 10 MINUTE) WHERE Id=" & id)
        Check("L21 di un'altra azienda: non si riprova", BancaSellaPayFirst.Sweep(cs, 2).FindAll(Function(x) x.AttemptId = a.Id).Count = 0 AndAlso Documents() = before)
        Dim swept As List(Of CardPayFirstResult) = BancaSellaPayFirst.Sweep(cs, 0)
        Check("L22 ripresa: ordine creato", swept.FindAll(Function(x) x.AttemptId = a.Id AndAlso x.Outcome = CardPayFirstOutcome.Created).Count = 1 AndAlso Documents() = before + 1 AndAlso Not BancaSellaPayFirst.HasPendingPayment(cs, 1, loginId))

        ' S9: un solo avviso per tentativo, riprovato se l'invio non riesce.
        Check("L23 avviso preso una volta", BancaSellaPayFirst.ClaimNotice(cs, a.Id, False) AndAlso Not BancaSellaPayFirst.ClaimNotice(cs, a.Id, False))
        Check("L24 avviso restituito", BancaSellaPayFirst.ClaimNotice(cs, a.Id, True) AndAlso BancaSellaPayFirst.ClaimNotice(cs, a.Id, False))

        ' S10: un negozio non dell'azienda non crea nulla.
        before = Documents()
        a = Attempt()
        r = BancaSellaPayFirst.ProcessBankResult(cs, "ALTRONEGOZIO", Bank(a, "OK"))
        Check("L25 negozio estraneo rifiutato", r.Outcome = CardPayFirstOutcome.Rejected AndAlso Documents() = before AndAlso StateOf(a) = "AVVIATO/")

        ' S11 (SITE-CARD-STATUS-QUERY-1A): il pagamento trovato chiedendo alla banca crea lo stesso ordine della notifica, una volta sola.
        a = Attempt()
        r = BancaSellaPayFirst.ProcessBankAnswer(cs, 1, a.Id, Found(a))
        doc = r.DocumentId.ToString(CultureInfo.InvariantCulture)
        Check("L30 ordine creato dalla domanda alla banca, pagato e con l'importo giusto", r.Outcome = CardPayFirstOutcome.Created AndAlso Documents() = before + 1 AndAlso CartRows() = 0 AndAlso StateOf(a) = "CREATO/" AndAlso
              Scalar("SELECT CONCAT(Pagato,'|',StatoPagamentoWeb) FROM documenti WHERE id=" & doc) = "1|2" AndAlso Decimal.Round(Decimal.Parse(Scalar("SELECT TotaleDocumento FROM documentipie WHERE DocumentiId=" & doc), CultureInfo.InvariantCulture), 2) = a.Amount)
        r = Confirm(a, "OK", code:="auth-1")
        Check("L31 notifica arrivata dopo, codice scritto in altro modo: un ordine e un incasso", r.Outcome = CardPayFirstOutcome.AlreadyCreated AndAlso Not r.SecondCharge AndAlso Documents() = before + 1 AndAlso Num("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=" & doc) = 1)
        Check("L32 domanda ripetuta: nulla", BancaSellaPayFirst.ProcessBankAnswer(cs, 1, a.Id, Found(a)) Is Nothing AndAlso Documents() = before + 1)

        before = Documents()
        a = Attempt()
        outcomes.Clear()
        workers.Clear()
        For i As Integer = 1 To 4
            Dim ask As Boolean = i Mod 2 = 0
            Dim worker As New Thread(Sub()
                                         Dim x As CardPayFirstResult = Nothing
                                         Try
                                             x = If(ask, BancaSellaPayFirst.ProcessBankAnswer(cs, 1, a.Id, Found(a)), Confirm(a, "OK"))
                                         Catch
                                         End Try
                                         SyncLock outcomes
                                             outcomes.Add(If(x Is Nothing, CardPayFirstOutcome.Ignored, x.Outcome))
                                         End SyncLock
                                     End Sub)
            workers.Add(worker)
            worker.Start()
        Next
        For Each worker As Thread In workers
            worker.Join()
        Next
        Check("L33 domanda e notifica insieme: un solo ordine, un solo incasso", Documents() = before + 1 AndAlso outcomes.FindAll(Function(o) o = CardPayFirstOutcome.Created).Count = 1 AndAlso StateOf(a) = "CREATO/" AndAlso
              Num("SELECT COUNT(*) FROM bancasella_ordini_pagati WHERE DocumentiId=(SELECT DocumentiId FROM bancasella_checkout_tentativi WHERE Id=" & a.Id.ToString(CultureInfo.InvariantCulture) & ")") = 1)
    End Sub

    Private Sub Cleanup()
        Dim mx As String = documentsBefore.ToString(CultureInfo.InvariantCulture)
        Dim login As String = loginId.ToString(CultureInfo.InvariantCulture)
        If documentsBefore <= 0 OrElse Documents() > 12 Then Throw New InvalidOperationException("LAB_PULIZIA_FERMATA")
        Exec("DELETE FROM bancasella_ordini_pagati WHERE DocumentiId>" & mx)
        Exec("DELETE FROM documentirighe_fepa WHERE DocumentirigheId IN (SELECT id FROM documentirighe WHERE DocumentiId>" & mx & ")")
        For Each table As String In New String() {"documentiagenti", "documentiplus", "documentipie", "controllaarrotondamento", "documentidestinazioni", "documentirighe"}
            Exec("DELETE FROM " & table & " WHERE DocumentiId>" & mx)
        Next
        Exec("DELETE FROM documenti WHERE id>" & mx)
        Exec("UPDATE articoli_giacenze SET Impegnata=" & reservedBefore & " WHERE MagazziniId=1 AND ArticoliId=" & articleId.ToString(CultureInfo.InvariantCulture) & " AND TCId=-1")
        Exec("DELETE FROM carrello WHERE LoginId=" & login)
        Exec("DELETE FROM bancasella_checkout_tentativi WHERE LoginId=" & login & " AND ShopLogin='" & ShopLogin & "'")
        For Each request As String In createdRequests
            Exec("DELETE FROM ordini_web_idempotenza WHERE RequestId='" & request & "'")
        Next
        Exec("DELETE FROM bancasella_impostazioni_azienda WHERE shopLogin='" & ShopLogin & "'")
    End Sub

    Function Main(ByVal args As String()) As Integer
        Try
            Rules()
            If args.Length > 0 AndAlso args(0) = "lab" Then
                Dim csb As New MySqlConnectionStringBuilder()
                csb.Server = "127.0.0.1"
                csb.Port = 13317UI
                csb.Database = "keepstore_regorder_lab_20261025"
                csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
                csb("Password") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
                csb.SslMode = MySqlSslMode.Required
                csb.TlsVersion = "Tls12"
                csb.ConnectionTimeout = 8UI
                csb.DefaultCommandTimeout = 60UI
                cs = csb.ConnectionString
                Lab()
            End If
        Catch ex As Exception
            Check("Z00 eccezione " & ex.GetType().Name & " " & ex.Message.Replace(vbCr, " ").Replace(vbLf, " "), False)
        End Try
        Console.WriteLine("RESULT CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function
End Module
