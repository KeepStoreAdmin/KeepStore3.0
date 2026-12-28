Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web
Imports System.Web.Caching
Imports System.Web.UI.WebControls
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-ONLINE-1A. Recesso online in due passi (dichiarazione, conferma) piu la ricevuta. Con accesso si scelgono i prodotti dell'ordine,
' senza accesso si scrive il numero dell'ordine. Regole e salvataggio stanno in KeepStoreWithdrawal; qui solo la pagina.
Partial Class recesso
    Inherits AntiCsrfPage

    Private Const ReceiptSessionKey As String = "KeepStore.WithdrawalReceiptId"
    Private Const MaxOpenFormsPerAddressHour As Integer = 5

    Private _tenant As StorefrontSeoTenantIdentity
    Private _settings As WithdrawalSettings
    Private _identity As OrderStorefrontIdentity

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        If Response.IsRequestBeingRedirected OrElse Response.StatusCode = 421 Then Return
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.AppendHeader("X-Robots-Tag", "noindex")

        _tenant = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        _settings = If(_tenant Is Nothing, New WithdrawalSettings(), KeepStoreWithdrawal.LoadSettings(_tenant.CompanyId))
        _identity = OrderStorefrontContext.Resolve(HttpContext.Current)
        If _identity IsNot Nothing AndAlso (_tenant Is Nothing OrElse _identity.CompanyId <> _tenant.CompanyId OrElse _identity.UtentiId <= 0) Then _identity = Nothing

        If Not _settings.Active Then
            ShowOff()
            Return
        End If
        pnlInfo.Visible = True
        litTitleIcon.Text = KeepStoreWithdrawalView.Icon
        litInfo.Text = KeepStoreWithdrawal.InformationHtml(_settings, CompanyLegalName(), CompanyAddress(), CompanyEmail())
        If IsPostBack Then
            pnlMessage.Visible = False   ' l'avviso del passo precedente non resta su quello nuovo
            Return
        End If

        If Request.QueryString("fatto") IsNot Nothing Then
            ShowSessionReceipt()
        ElseIf Request.QueryString("ricevuta") IsNot Nothing Then
            ShowOwnedReceipt(Convert.ToString(Request.QueryString("ricevuta"), CultureInfo.InvariantCulture))
        ElseIf RequestedOrderId() > 0 Then
            If _identity Is Nothing Then ShowChoose() Else ShowAccountForm(RequestedOrderId())
        Else
            ShowChoose()
        End If
    End Sub

    ' ---------------------------------------------------------------- passi

    Private Sub ShowOnly(ByVal panel As Panel)
        For Each item As Panel In New Panel() {pnlOff, pnlChoose, pnlForm, pnlCheck, pnlDone}
            item.Visible = item Is panel
        Next
    End Sub

    Private Sub ShowOff()
        ShowOnly(pnlOff)
        pnlInfo.Visible = False
        Dim href As String = KeepStoreContactLinks.BuildMailtoHref(CompanyEmail())
        lnkOffMail.Visible = href.Length > 0
        lnkOffMail.NavigateUrl = href
        lnkOffMail.Text = HttpUtility.HtmlEncode(CompanyEmail())
    End Sub

    Private Sub ShowChoose()
        ShowOnly(pnlChoose)
        phOrders.Visible = False
        phSignIn.Visible = _identity Is Nothing
        If _identity Is Nothing Then
            lnkSignIn.NavigateUrl = PostLoginReturnUrlPolicy.BuildLoginUrl(HttpContext.Current, Request.RawUrl)
            Return
        End If
        Try
            Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                Dim orders As List(Of WithdrawalOrder) = KeepStoreWithdrawal.LoadOrders(connection, _identity, 20)
                phOrders.Visible = orders.Count > 0
                rptOrders.DataSource = orders
                rptOrders.DataBind()
            End Using
        Catch ex As MySqlException
            LogFailure("orders", ex)
        End Try
    End Sub

    Private Sub ShowAccountForm(ByVal documentId As Integer)
        Dim order As WithdrawalOrder = Nothing
        Try
            Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                order = KeepStoreWithdrawal.LoadOrder(connection, _identity, documentId)
                If order IsNot Nothing Then KeepStoreWithdrawalView.FillPhotos(connection, order.Lines)
            End Using
        Catch ex As MySqlException
            LogFailure("order", ex)
        End Try
        If order Is Nothing Then
            ShowChoose()
            ShowMessage("Non troviamo questo ordine fra quelli fatti dal sito con il tuo account. Puoi continuare scrivendo il numero dell'ordine.")
            Return
        End If
        Dim available As List(Of WithdrawalLine) = order.Lines.FindAll(Function(x) x.Remaining > 0D)
        If available.Count = 0 Then
            ShowChoose()
            ShowMessage("Per questo ordine hai gi" & ChrW(224) & " inviato il recesso di tutti i prodotti. Trovi le ricevute nel dettaglio dell'ordine.")
            Return
        End If

        ViewState("OrderId") = order.DocumentId
        ViewState("Number") = order.Number
        ViewState("Year") = order.OrderYear
        ViewState("RequestKey") = KeepStoreWithdrawal.NewRequestKey()
        ShowOnly(pnlForm)
        phAccountForm.Visible = True
        phOpenForm.Visible = False
        litOrder.Text = "Ordine n. " & order.Number.ToString(CultureInfo.InvariantCulture) & " del " & OrderDateText(order.OrderDate)
        rptLines.DataSource = available
        rptLines.DataBind()
        PrefillCustomer()
        FillReasons()
    End Sub

    Private Sub ShowOpenForm()
        If ViewState("OrderId") IsNot Nothing OrElse ViewState("RequestKey") Is Nothing Then ViewState("RequestKey") = KeepStoreWithdrawal.NewRequestKey()
        ViewState("OrderId") = Nothing
        ShowOnly(pnlForm)
        phAccountForm.Visible = False
        phOpenForm.Visible = True
        FillReasons()
    End Sub

    ' Indirizzo di reso gia nel modulo. Il motivo non e ancora scelto: chi paga si dice con la riserva dei prodotti difettosi.
    Private Sub ShowReturnAddress()
        Dim address As String = ReturnAddress()
        pnlReturn.Visible = address.Length > 0
        litReturnTo.Text = HttpUtility.HtmlEncode(CompanyLegalName()) & "<br />" & HttpUtility.HtmlEncode(address).Replace(vbLf, "<br />")
        litReturnCost.Text = KeepStoreWithdrawal.ReturnCostText(False, _settings.CustomerPaysReturn).TrimEnd("."c) & If(_settings.CustomerPaysReturn, ", salvo prodotti difettosi, danneggiati o sbagliati.", ".")
    End Sub

    Private Function ReturnAddress() As String
        Return If(_settings.ReturnAddress.Length > 0, _settings.ReturnAddress, CompanyAddress()).Replace(vbCr, "").Trim()
    End Function

    ' Motivi impostati dal negozio, sempre facoltativi. Senza motivi resta il solo campo libero. Una scelta gia fatta resta.
    Private Sub FillReasons()
        ShowReturnAddress()
        Dim chosen As String = ddlReason.SelectedValue
        Dim reasons As New List(Of WithdrawalReason)()
        Try
            Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                reasons = KeepStoreWithdrawal.LoadReasons(connection, _tenant.CompanyId)
            End Using
        Catch ex As MySqlException
            LogFailure("reasons", ex)
        End Try
        pnlReason.Visible = reasons.Count > 0
        ddlReason.Items.Clear()
        If reasons.Count = 0 Then
            lblReason.Text = "Motivo (facoltativo)"
            Return
        End If
        lblReason.Text = "Vuoi aggiungere qualcosa? (facoltativo)"
        ddlReason.Items.Add(New ListItem("Preferisco non dirlo", "0"))
        Dim issues As New List(Of String)()
        For Each reason As WithdrawalReason In reasons
            ddlReason.Items.Add(New ListItem(reason.Label, reason.Id.ToString(CultureInfo.InvariantCulture)))
            If reason.ProductIssue Then issues.Add(reason.Id.ToString(CultureInfo.InvariantCulture))
        Next
        ddlReason.Items.Add(New ListItem(KeepStoreWithdrawal.OtherReasonLabel, KeepStoreWithdrawal.OtherReasonId.ToString(CultureInfo.InvariantCulture)))
        ViewState("IssueReasons") = String.Join(",", issues.ToArray())
        If ddlReason.Items.FindByValue(chosen) IsNot Nothing Then ddlReason.SelectedValue = chosen
    End Sub

    Private Function SelectedReasonId() As Integer
        Return If(ddlReason.Items.Count = 0, 0, ToInt(ddlReason.SelectedValue))
    End Function

    Private Function SelectedReasonIsIssue() As Boolean
        Return SelectedReasonId() > 0 AndAlso Array.IndexOf(Convert.ToString(ViewState("IssueReasons"), CultureInfo.InvariantCulture).Split(","c), ddlReason.SelectedValue) >= 0
    End Function

    Protected Sub rptLines_ItemDataBound(ByVal sender As Object, ByVal e As RepeaterItemEventArgs) Handles rptLines.ItemDataBound
        Dim line As WithdrawalLine = TryCast(e.Item.DataItem, WithdrawalLine)
        If line Is Nothing Then Return
        Dim list As DropDownList = DirectCast(e.Item.FindControl("ddlQty"), DropDownList)
        list.Items.Add(New ListItem("0", "0"))
        Dim whole As Integer = CInt(Math.Min(500D, Math.Floor(line.Remaining)))
        For i As Integer = 1 To whole
            list.Items.Add(New ListItem(i.ToString(CultureInfo.InvariantCulture), i.ToString(CultureInfo.InvariantCulture)))
        Next
        If line.Remaining <> whole Then list.Items.Add(New ListItem(KeepStoreWithdrawal.FormatQuantity(line.Remaining), line.Remaining.ToString(CultureInfo.InvariantCulture)))
        list.Attributes("aria-label") = "Pezzi da restituire: " & line.Description
    End Sub

    Private Sub PrefillCustomer()
        Try
            Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                Using command As New MySqlCommand("SELECT CognomeNome, RagioneSociale, Email FROM utenti WHERE Id = @id AND AziendeId = @companyId", connection)
                    command.Parameters.Add("@id", MySqlDbType.Int64).Value = _identity.UtentiId
                    command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = _identity.CompanyId
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        If reader.Read() Then
                            txtName.Text = KeepStoreWithdrawal.Clean(reader("CognomeNome"), 120, False)
                            If txtName.Text.Length = 0 Then txtName.Text = KeepStoreWithdrawal.Clean(reader("RagioneSociale"), 120, False)
                            txtEmail.Text = KeepStoreWithdrawal.Clean(reader("Email"), 180, False)
                        End If
                    End Using
                End Using
            End Using
        Catch ex As MySqlException
            LogFailure("customer", ex)
        End Try
    End Sub

    ' ---------------------------------------------------------------- pulsanti

    ' AntiCsrfPage rifiuta un invio non valido con un ritorno alla pagina, ma gli eventi partirebbero lo stesso: ogni pulsante passa da qui.
    Private Function CanHandle() As Boolean
        If Response.IsRequestBeingRedirected OrElse Response.StatusCode = 421 OrElse _tenant Is Nothing Then Return False
        If _settings.Active Then Return True
        ShowOff()
        ShowMessage("In questo momento non possiamo registrare il recesso dal sito: scrivici, la tua e-mail vale come dichiarazione.")
        Return False
    End Function

    Protected Sub btnOpenForm_Click(ByVal sender As Object, ByVal e As EventArgs)
        If CanHandle() Then ShowOpenForm()
    End Sub

    Protected Sub btnContinue_Click(ByVal sender As Object, ByVal e As EventArgs)
        If Not CanHandle() Then Return
        If SessionLost() Then Return
        Dim problem As String = ValidateForm()
        If problem.Length > 0 Then
            ShowMessage(problem)
            Return
        End If
        ShowOnly(pnlCheck)
        litCheck.Text = CheckText()
        litNextReceipt.Text = If(IsAccountRequest(), "Ricevi subito la conferma a " & txtEmail.Text.Trim() & ".",
                                 "Vedi subito la ricevuta da stampare. Se numero, anno ed e-mail sono quelli dell'ordine, la ricevi anche per e-mail.")
        litNextReturn.Text = "Rispedisci i prodotti entro 14 giorni da oggi" & If(ReturnAddress().Length > 0, " a: " & CompanyLegalName() & ", " & ReturnAddress().Replace(vbLf, ", "), "") & ". " & ReturnCostText(SelectedReasonIsIssue())
    End Sub

    Protected Sub btnBack_Click(ByVal sender As Object, ByVal e As EventArgs)
        If CanHandle() AndAlso Not SessionLost() Then ShowOnly(pnlForm)
    End Sub

    Protected Sub btnConfirm_Click(ByVal sender As Object, ByVal e As EventArgs)
        If Not CanHandle() Then Return
        If SessionLost() Then Return
        Dim problem As String = ValidateForm()
        If problem.Length > 0 Then
            ShowOnly(pnlForm)
            ShowMessage(problem)
            Return
        End If

        Dim withdrawal As New WithdrawalRequest() With {
            .RequestKey = Convert.ToString(ViewState("RequestKey"), CultureInfo.InvariantCulture),
            .CustomerName = txtName.Text, .Email = txtEmail.Text, .Reason = txtReason.Text, .ReasonId = SelectedReasonId()
        }
        Dim result As WithdrawalResult = Nothing
        Try
            Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                If IsAccountRequest() Then
                    withdrawal.DocumentId = CInt(ViewState("OrderId"))
                    withdrawal.Quantities = SelectedQuantities()
                    result = KeepStoreWithdrawal.SaveForAccount(connection, _identity, CompanyLegalName(), withdrawal, DateTime.UtcNow)
                Else
                    If Not TakeAddressTurn(withdrawal.RequestKey) Then
                        result = New WithdrawalResult() With {.Outcome = WithdrawalOutcome.LimitReached}
                    Else
                        withdrawal.OrderNumber = txtNumber.Text
                        withdrawal.OrderYear = ParseYear()
                        withdrawal.ProductsText = txtProducts.Text
                        result = KeepStoreWithdrawal.SaveOpenForm(connection, _tenant.CompanyId, CompanyLegalName(), withdrawal, DateTime.UtcNow)
                    End If
                End If
                If result.Receipt IsNot Nothing Then KeepStoreWithdrawalEmail.DeliverPending(connection, result.Receipt, EmailBrand(), result.Outcome = WithdrawalOutcome.Saved, MailContext())
            End Using
        Catch ex As MySqlException
            If result Is Nothing Then result = New WithdrawalResult() With {.Outcome = WithdrawalOutcome.Unavailable}
            LogFailure("save", ex)
        End Try

        If result.Receipt IsNot Nothing Then
            Session(ReceiptSessionKey) = result.Receipt.Id
            Response.Redirect("recesso.aspx?fatto=1", False)
            Context.ApplicationInstance.CompleteRequest()
            Return
        End If
        KeepStoreLog.Info("recesso", "result=rejected outcome=" & result.Outcome.ToString(), HttpContext.Current)
        ' la dichiarazione scritta resta nella pagina: il cliente puo correggere o riprovare senza ricominciare
        Select Case result.Outcome
            Case WithdrawalOutcome.QuantityExceeded
                ShowAccountForm(CInt(ViewState("OrderId")))
                If pnlForm.Visible Then ShowMessage("Alcuni pezzi risultano gi" & ChrW(224) & " in un altro recesso: controlla le quantit" & ChrW(224) & " rimaste.")
            Case WithdrawalOutcome.Busy
                ShowMessage("L'ordine " & ChrW(232) & " in lavorazione proprio adesso. Il recesso non " & ChrW(232) & " ancora stato inviato: premi di nuovo " & ChrW(171) & "Conferma recesso" & ChrW(187) & " fra qualche secondo.")
            Case WithdrawalOutcome.OrderNotFound
                ToOpenForm("Non riusciamo a verificare l'ordine con il tuo account. Controlla i dati e invia da qui: il recesso vale allo stesso modo.")
            Case WithdrawalOutcome.Invalid
                ShowOnly(pnlForm)
                ShowMessage("Controlla i dati inseriti: il recesso non " & ChrW(232) & " ancora stato inviato.")
            Case Else
                ShowMessage("Il recesso non " & ChrW(232) & " stato registrato dal sito. Riprova pi" & ChrW(249) & " tardi oppure scrivici" & If(CompanyEmail().Length > 0, " a " & CompanyEmail(), "") & ": la tua e-mail vale come dichiarazione.")
        End Select
    End Sub

    Protected Sub btnResend_Click(ByVal sender As Object, ByVal e As EventArgs)
        If Not CanHandle() Then Return
        Dim id As Integer = ToInt(ViewState("ReceiptId"))
        If id <= 0 Then Return
        Try
            Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                Dim receipt As WithdrawalReceipt = KeepStoreWithdrawal.LoadReceipt(connection, _tenant.CompanyId, id)
                If receipt Is Nothing OrElse Not (ToInt(Session(ReceiptSessionKey)) = id OrElse (_identity IsNot Nothing AndAlso receipt.UtentiId = _identity.UtentiId)) Then
                    ShowChoose()
                    ShowMessage("La sessione " & ChrW(232) & " scaduta: accedi per rivedere la ricevuta nel dettaglio dell'ordine.")
                    Return
                End If
                Dim before As Integer = receipt.ReceiptState
                KeepStoreWithdrawalEmail.DeliverPending(connection, receipt, EmailBrand(), False, MailContext())
                ShowReceipt(receipt, KeepStoreWithdrawalView.LoadReceiptLines(connection, receipt))
                If before <> KeepStoreWithdrawal.DeliverySent AndAlso receipt.ReceiptState <> KeepStoreWithdrawal.DeliverySent Then ShowMessage("L'e-mail non " & ChrW(232) & " partita. Aspetta un minuto e riprova, oppure stampa la ricevuta: il recesso " & ChrW(232) & " valido.")
            End Using
        Catch ex As MySqlException
            LogFailure("resend", ex)
            ShowMessage("L'e-mail non " & ChrW(232) & " partita. Stampa la ricevuta: il recesso " & ChrW(232) & " valido.")
        End Try
    End Sub

    ' Sessione scaduta mentre il cliente compilava: niente va perso, continua col modulo senza accesso gia compilato.
    Private Function SessionLost() As Boolean
        If Not IsAccountRequest() OrElse _identity IsNot Nothing Then Return False
        ToOpenForm("La sessione " & ChrW(232) & " scaduta. Abbiamo tenuto i tuoi dati: controllali e invia da qui, oppure accedi di nuovo e riparti dall'ordine.")
        Return True
    End Function

    Private Sub ToOpenForm(ByVal message As String)
        Dim products As String = SelectedProductsText()
        Dim number As String = Convert.ToString(ViewState("Number"), CultureInfo.InvariantCulture)
        Dim orderYear As String = Convert.ToString(ViewState("Year"), CultureInfo.InvariantCulture)
        ShowOpenForm()
        If txtNumber.Text.Length = 0 Then txtNumber.Text = number
        If txtYear.Text.Length = 0 Then txtYear.Text = orderYear
        If txtProducts.Text.Length = 0 Then txtProducts.Text = products
        ShowMessage(message)
    End Sub

    ' ---------------------------------------------------------------- ricevuta

    Private Sub ShowSessionReceipt()
        Dim id As Integer = ToInt(Session(ReceiptSessionKey))
        Dim receipt As WithdrawalReceipt = Nothing
        Dim lines As List(Of WithdrawalLine) = Nothing
        If id > 0 Then
            Try
                Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                    receipt = KeepStoreWithdrawal.LoadReceipt(connection, _tenant.CompanyId, id)
                    lines = KeepStoreWithdrawalView.LoadReceiptLines(connection, receipt)
                End Using
            Catch ex As MySqlException
                LogFailure("receipt", ex)
            End Try
        End If
        If receipt Is Nothing Then
            ShowChoose()
            ShowMessage("Per rivedere la ricevuta accedi e apri il dettaglio dell'ordine, oppure cerca l'e-mail di conferma.")
        Else
            ShowReceipt(receipt, lines)
        End If
    End Sub

    Private Sub ShowOwnedReceipt(ByVal reference As String)
        Dim receipt As WithdrawalReceipt = Nothing
        Dim lines As List(Of WithdrawalLine) = Nothing
        If _identity IsNot Nothing Then
            Try
                Using connection As MySqlConnection = KeepStoreWithdrawal.OpenConfigured()
                    receipt = KeepStoreWithdrawal.LoadOwnedReceipt(connection, _identity, reference)
                    lines = KeepStoreWithdrawalView.LoadReceiptLines(connection, receipt)
                End Using
            Catch ex As MySqlException
                LogFailure("receipt", ex)
            End Try
        End If
        If receipt Is Nothing Then
            ShowChoose()
            ShowMessage("Ricevuta non disponibile con questo accesso.")
        Else
            ShowReceipt(receipt, lines)
        End If
    End Sub

    Private Sub ShowReceipt(ByVal receipt As WithdrawalReceipt, ByVal lines As List(Of WithdrawalLine))
        ShowOnly(pnlDone)
        ViewState("ReceiptId") = receipt.Id
        litTitle.Text = "Recesso inviato"
        litTitleIcon.Text = String.Empty
        ShowBrand()
        litFactReference.Text = receipt.Reference
        litFactOrder.Text = "n. " & receipt.OrderNumber & " dell'anno " & receipt.OrderYear.ToString(CultureInfo.InvariantCulture)
        litFactSent.Text = receipt.SentAt.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture) & " alle " & receipt.SentAt.ToString("HH:mm:ss", CultureInfo.InvariantCulture)
        phReceiptLines.Visible = lines IsNot Nothing AndAlso lines.Count > 0
        rptReceiptLines.DataSource = lines
        rptReceiptLines.DataBind()
        litDone.Text = "Abbiamo ricevuto il tuo recesso il " & receipt.SentAt.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture) & " alle " & receipt.SentAt.ToString("HH:mm:ss", CultureInfo.InvariantCulture) & "."
        Select Case receipt.ReceiptState
            Case KeepStoreWithdrawal.DeliverySent
                If receipt.Origin = KeepStoreWithdrawal.OriginAccount Then
                    litDelivery.Text = "La conferma " & ChrW(232) & " partita per " & receipt.Email & "."
                Else
                    litDelivery.Text = OpenFormDeliveryText()
                End If
            Case KeepStoreWithdrawal.DeliveryNotPlanned
                litDelivery.Text = OpenFormDeliveryText()
            Case Else
                litDelivery.Text = If(receipt.Origin = KeepStoreWithdrawal.OriginAccount, "L'e-mail di conferma non " & ChrW(232) & " ancora partita: il recesso " & ChrW(232) & " valido lo stesso. Stampa o salva questa ricevuta.", OpenFormDeliveryText())
        End Select
        btnResend.Visible = receipt.Origin = KeepStoreWithdrawal.OriginAccount AndAlso (receipt.ReceiptState = KeepStoreWithdrawal.DeliveryPending OrElse receipt.ReceiptState = KeepStoreWithdrawal.DeliveryFailed)
        litReceipt.Text = receipt.Text
        litState.Text = KeepStoreWithdrawal.StateLabel(receipt.StateId)
        litReference.Text = receipt.Reference
        Dim shipTo As String = ReturnAddress().Replace(vbLf, ", ")
        litShipTo.Text = "Rispedisci i prodotti entro 14 giorni" & If(shipTo.Length > 0, " a: " & CompanyLegalName() & ", " & shipTo, "") & ". " & ReturnCostText(receipt.ProductIssue)
        ' Istruzioni, etichetta e tagliando servono solo finche' il pacco non e' arrivato (stato 1). Dopo si stampa la sola ricevuta.
        phWhatNow.Visible = receipt.StateId = 1
        If receipt.StateId = 1 Then
            litSheet.Text = KeepStoreWithdrawalSheet.Html(SheetData(receipt, lines))
            litPrint.Text = "Stampa il foglio per il reso"
            phNoPrinter.Visible = True
        End If
        If _identity IsNot Nothing AndAlso receipt.UtentiId = _identity.UtentiId Then
            lnkOrder.Visible = True
            lnkOrder.NavigateUrl = "~/documenti.aspx?t=4"
            lnkOrder.Text = "Vai ai tuoi ordini"
        End If
    End Sub

    Private Function SheetData(ByVal receipt As WithdrawalReceipt, ByVal lines As List(Of WithdrawalLine)) As WithdrawalSheetData
        Dim data As New WithdrawalSheetData() With {
            .LogoAlt = Convert.ToString(_tenant.CompanyName, CultureInfo.InvariantCulture), .CompanyName = CompanyLegalName(), .SupportEmail = CompanyEmail(),
            .Reference = receipt.Reference, .OrderText = "n. " & receipt.OrderNumber & " del " & receipt.OrderYear.ToString(CultureInfo.InvariantCulture), .SentAt = receipt.SentAt,
            .ReturnAddress = ReturnAddress(), .CostText = ReturnCostText(receipt.ProductIssue), .Declaration = receipt.Text
        }
        If LogoFile().Length > 0 Then data.LogoUrl = ResolveUrl("~" & KeepStoreEmailLogo.LogoBasePath & LogoFile())
        If CompanyAddress().Length > 0 Then data.CompanyRows.Add(CompanyAddress().Replace(vbLf, ", "))
        If HasLegalProfile() AndAlso _tenant.LegalProfile.VatNumber.Length > 0 Then data.CompanyRows.Add("P.IVA " & _tenant.LegalProfile.VatNumber)
        If lines IsNot Nothing Then
            For Each line As WithdrawalLine In lines
                data.Products.Add(New WithdrawalSheetProduct() With {.Code = line.Code, .Description = line.Description, .Quantity = KeepStoreWithdrawal.FormatQuantity(line.Quantity)})
            Next
        End If
        Return data
    End Function

    ' Testata del foglio stampato: logo e dati del negozio.
    Private Sub ShowBrand()
        Dim fileName As String = LogoFile()
        pnlBrand.Visible = True
        imgBrand.Visible = fileName.Length > 0
        imgBrand.ImageUrl = "~" & KeepStoreEmailLogo.LogoBasePath & fileName
        imgBrand.AlternateText = Convert.ToString(_tenant.CompanyName, CultureInfo.InvariantCulture)
        Dim rows As New List(Of String)()
        rows.Add(CompanyLegalName())
        If CompanyAddress().Length > 0 Then rows.Add(CompanyAddress().Replace(vbLf, ", "))
        If HasLegalProfile() AndAlso _tenant.LegalProfile.VatNumber.Length > 0 Then rows.Add("P.IVA " & _tenant.LegalProfile.VatNumber)
        If CompanyEmail().Length > 0 Then rows.Add(CompanyEmail())
        litBrand.Text = HttpUtility.HtmlEncode(String.Join(vbLf, rows.ToArray())).Replace(vbLf, "<br />")
    End Sub

    Private Function HasLegalProfile() As Boolean
        Return _tenant IsNot Nothing AndAlso _tenant.LegalProfile IsNot Nothing AndAlso _tenant.LegalProfile.CompanyId = _tenant.CompanyId
    End Function

    ' Uguale per tutti, cosi non dice se l'ordine esiste.
    Private Shared Function OpenFormDeliveryText() As String
        Return "Stampa o salva questa ricevuta. Se numero, anno ed e-mail sono quelli dell'ordine, la ricevi anche per e-mail; altrimenti ti rispondiamo noi."
    End Function

    ' ---------------------------------------------------------------- dati della pagina

    Private Function IsAccountRequest() As Boolean
        Return ToInt(ViewState("OrderId")) > 0
    End Function

    Private Function SelectedQuantities() As Dictionary(Of Integer, Decimal)
        Dim result As New Dictionary(Of Integer, Decimal)()
        For Each item As RepeaterItem In rptLines.Items
            Dim rowId As Integer = ToInt(DirectCast(item.FindControl("hfRow"), HiddenField).Value)
            Dim quantity As Decimal
            If rowId > 0 AndAlso Decimal.TryParse(DirectCast(item.FindControl("ddlQty"), DropDownList).SelectedValue, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, quantity) AndAlso quantity > 0D Then result(rowId) = quantity
        Next
        Return result
    End Function

    Private Function SelectedProductsText() As String
        Dim lines As New List(Of String)()
        For Each item As RepeaterItem In rptLines.Items
            Dim list As DropDownList = DirectCast(item.FindControl("ddlQty"), DropDownList)
            If list.SelectedValue <> "0" AndAlso list.SelectedItem IsNot Nothing Then lines.Add(list.SelectedItem.Text & " x " & list.Attributes("aria-label").Replace("Pezzi da restituire: ", ""))
        Next
        Return String.Join(vbLf, lines.ToArray())
    End Function

    Private Function ValidateForm() As String
        If IsAccountRequest() Then
            If SelectedQuantities().Count = 0 Then Return "Scegli almeno un prodotto e quanti pezzi vuoi restituire."
        Else
            If txtNumber.Text.Trim().Length = 0 Then Return "Scrivi il numero dell'ordine."
            If ParseYear() = 0 Then Return "Scrivi l'anno dell'ordine con quattro cifre, per esempio " & DateTime.Today.Year.ToString(CultureInfo.InvariantCulture) & "."
            If txtProducts.Text.Trim().Length = 0 Then Return "Scrivi quali prodotti vuoi restituire, oppure " & ChrW(171) & "tutto l'ordine" & ChrW(187) & "."
        End If
        If KeepStoreWithdrawal.Clean(txtName.Text, 120, False).Length = 0 Then Return "Scrivi il tuo nome e cognome."
        If Not KeepStoreWithdrawal.IsEmail(txtEmail.Text.Trim()) Then Return "Controlla l'e-mail: serve per mandarti la conferma."
        Return String.Empty
    End Function

    Private Function ParseYear() As Integer
        Dim value As Integer
        If Integer.TryParse(txtYear.Text.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, value) AndAlso value >= 2000 AndAlso value <= DateTime.Today.Year Then Return value
        Return 0
    End Function

    Private Function CheckText() As String
        Dim number As String = If(IsAccountRequest(), Convert.ToString(ViewState("Number"), CultureInfo.InvariantCulture), txtNumber.Text.Trim())
        Dim orderYear As String = If(IsAccountRequest(), Convert.ToString(ViewState("Year"), CultureInfo.InvariantCulture), txtYear.Text.Trim())
        Dim text As String = "Notifico il recesso dal contratto di vendita relativo all'ordine n. " & number & " dell'anno " & orderYear & ", per questi prodotti:" & vbLf &
                             If(IsAccountRequest(), SelectedProductsText(), KeepStoreWithdrawal.Clean(txtProducts.Text, 2000, True)) & vbLf & vbLf &
                             "Nome: " & KeepStoreWithdrawal.Clean(txtName.Text, 120, False) & vbLf & "E-mail per la conferma: " & txtEmail.Text.Trim()
        Dim reason As String = KeepStoreWithdrawal.ReasonText(If(SelectedReasonId() <> 0, ddlReason.SelectedItem.Text, String.Empty), KeepStoreWithdrawal.Clean(txtReason.Text, 1000, True))
        If reason.Length > 0 Then text &= vbLf & "Motivo: " & reason
        Return text
    End Function

    Private Function ReturnCostText(ByVal productIssue As Boolean) As String
        Return KeepStoreWithdrawal.ReturnCostText(productIssue, _settings.CustomerPaysReturn)
    End Function

    ' Freno per chi manda molti moduli dallo stesso collegamento: solo in memoria per un'ora, nessun indirizzo salvato nel database. Riprovare la stessa richiesta non conta due volte.
    Private Function TakeAddressTurn(ByVal requestKey As String) As Boolean
        Dim cacheKey As String = "KeepStore.Withdrawal.Turn|" & _tenant.CompanyId.ToString(CultureInfo.InvariantCulture) & "|" & Convert.ToString(Request.UserHostAddress, CultureInfo.InvariantCulture)
        Dim fresh As New HashSet(Of String)(StringComparer.Ordinal)
        Dim seen As HashSet(Of String) = TryCast(HttpRuntime.Cache.Add(cacheKey, fresh, Nothing, DateTime.UtcNow.AddHours(1), Cache.NoSlidingExpiration, CacheItemPriority.Normal, Nothing), HashSet(Of String))
        If seen Is Nothing Then seen = fresh
        SyncLock seen
            If seen.Contains(requestKey) Then Return True
            If seen.Count >= MaxOpenFormsPerAddressHour Then Return False
            seen.Add(requestKey)
            Return True
        End SyncLock
    End Function

    Private Function RequestedOrderId() As Integer
        Dim value As Integer
        Integer.TryParse(Request.QueryString("ordine"), NumberStyles.None, CultureInfo.InvariantCulture, value)
        Return value
    End Function

    Protected Function OrderDateText(ByVal value As Object) As String
        If value Is Nothing OrElse Not TypeOf value Is DateTime OrElse DirectCast(value, DateTime) = DateTime.MinValue Then Return String.Empty
        Return DirectCast(value, DateTime).ToString("dd/MM/yyyy", CultureInfo.InvariantCulture)
    End Function

    Private Function CompanyLegalName() As String
        If _tenant Is Nothing Then Return String.Empty
        If HasLegalProfile() AndAlso _tenant.LegalProfile.LegalName.Length > 0 Then Return _tenant.LegalProfile.LegalName
        Return Convert.ToString(_tenant.CompanyName, CultureInfo.InvariantCulture)
    End Function

    Private Function CompanyAddress() As String
        Return KeepStoreWithdrawal.AddressOfCompany(_tenant)
    End Function

    Private Function CompanyEmail() As String
        Return If(_tenant Is Nothing, String.Empty, Convert.ToString(_tenant.SupportEmail, CultureInfo.InvariantCulture).Trim())
    End Function

    ' Nome del logo dell'azienda solo se il file esiste, altrimenti vuoto.
    Private Function LogoFile() As String
        Dim fileName As String = KeepStoreEmailLogo.SafeLogoFileName(_tenant.LogoFileName)
        Try
            If System.IO.File.Exists(Server.MapPath("~" & KeepStoreEmailLogo.LogoBasePath & fileName)) Then Return fileName
        Catch ex As HttpException
        End Try
        Return String.Empty
    End Function

    Private Function EmailBrand() As KeepStoreEmailBrandInfo
        Dim fileName As String = LogoFile()
        Dim brand As New KeepStoreEmailBrandInfo() With {
            .CompanyName = _tenant.CompanyName, .SupportEmail = _tenant.SupportEmail, .SiteUrl = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "/"),
            .LogoWeb = If(fileName.Length > 0, fileName, KeepStoreEmailLogo.SafeLogoFileName(String.Empty)), .AddressLine = CompanyAddress().Replace(vbLf, ", ")
        }
        If HasLegalProfile() Then brand.VatNumber = _tenant.LegalProfile.VatNumber
        Return brand
    End Function

    ' Solo dati dell'azienda: serve anche agli invii rimasti indietro.
    Private Function MailContext() As WithdrawalMailContext
        Dim siteUrl As String = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "/")
        Return New WithdrawalMailContext() With {
            .ReturnTo = If(ReturnAddress().Length > 0, CompanyLegalName() & ", " & ReturnAddress().Replace(vbLf, ", "), String.Empty),
            .CustomerPaysReturn = _settings.CustomerPaysReturn,
            .PageUrl = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "/" & KeepStoreWithdrawal.PageName),
            .LinesOf = Function(connection, receipt) KeepStoreWithdrawalView.MailLines(connection, receipt, siteUrl)
        }
    End Function

    Private Sub ShowMessage(ByVal message As String)
        pnlMessage.Visible = True
        litMessage.Text = message
    End Sub

    Private Shared Function ToInt(ByVal value As Object) As Integer
        Dim parsed As Integer
        Integer.TryParse(Convert.ToString(value, CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, parsed)
        Return parsed
    End Function

    Private Shared Sub LogFailure(ByVal phase As String, ByVal ex As MySqlException)
        KeepStoreLog.Error("recesso", "result=failed phase=" & phase & " code=" & ex.Number.ToString(CultureInfo.InvariantCulture), Nothing, HttpContext.Current)
    End Sub
End Class
