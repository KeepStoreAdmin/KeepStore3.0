Imports System
Imports System.Data
Imports System.Configuration
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports MySql.Data.MySqlClient
Imports System.Web.UI
Imports System.Web.UI.WebControls
Imports System.Web.UI.HtmlControls
Imports System.Security.Cryptography
Imports System.Web
Imports System.Text.RegularExpressions


Public Partial Class carrello
    Inherits System.Web.UI.Page

Private Shared ReadOnly CartCulture As CultureInfo = CultureInfo.GetCultureInfo("it-IT")
Private Const CartRecoveryCodeKey As String = "ks_cart_recovery_code"
Private Const CartRecoveryCreatedUtcKey As String = "ks_cart_recovery_created_utc"
Private _cartHasItems As Boolean = True
Private _cartReadUnavailable As Boolean
' Totali del documento: letti SOLO dalla routine di database Carrello_Totali (fonte unica). Se la routine
' non risponde (non installata, EXECUTE mancante, errore, riga incompleta) lo stato resta "non disponibile":
' nessun ripiego sul calcolo del web e la bozza di checkout non viene sigillata.
Private _cartTotalsUnavailable As Boolean
Private Const CartTotalsPlaceholder As String = "n/d"

Private Enum CartTotalsOutcome
    NotApplicable = 0
    Ok = 1
    Unavailable = 2
End Enum

Private Class InventoryAvailabilityDisplayLine
    Public CommercialCode As String
    Public Requested As String
    Public Available As String
End Class

Protected Overrides Sub InitializeCulture()
    System.Threading.Thread.CurrentThread.CurrentCulture = CartCulture
    System.Threading.Thread.CurrentThread.CurrentUICulture = CartCulture
    MyBase.InitializeCulture()
End Sub

Private Shared Function FormatCurrencyIt(ByVal value As Double) As String
    Return UiPriceFormatter.FormatStorefrontAmount(value)
End Function

Private Shared Function FormatPromoDateOnly(ByVal value As Object) As String
    If value Is Nothing OrElse value Is DBNull.Value Then Return ""

    Dim parsed As Date
    If TypeOf value Is Date Then
        parsed = DirectCast(value, Date)
    ElseIf Not Date.TryParse(Convert.ToString(value).Trim(), CartCulture, DateTimeStyles.None, parsed) AndAlso
           Not Date.TryParse(Convert.ToString(value).Trim(), CultureInfo.InvariantCulture, DateTimeStyles.None, parsed) Then
        Return ""
    End If

    Return parsed.ToString("dd/MM/yyyy", CartCulture)
End Function

Private Shared Function ParseDecimalForDb(ByVal value As Object, Optional ByVal def As Decimal = 0D) As Decimal
    If value Is Nothing OrElse value Is DBNull.Value Then Return def

    Dim s As String = value.ToString().Trim()
    If s = "" Then Return def

    Dim d As Decimal
    Dim t As String = NormalizeDecimalForDb(s)
    If Decimal.TryParse(t, NumberStyles.Any, CultureInfo.InvariantCulture, d) Then Return d
    If Decimal.TryParse(s, NumberStyles.Any, CartCulture, d) Then Return d
    If Decimal.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, d) Then Return d

    Return def
End Function

Private Shared Function NormalizeMoneyText(ByVal value As String) As String
    If value Is Nothing Then Return ""
    Return value.Replace(ChrW(8364), "").Replace(ChrW(226) & ChrW(8218) & ChrW(172), "").Replace("&euro;", "").Replace("&#8364;", "").Replace(ChrW(8722), "-").Trim()
End Function

Private Shared Function NormalizeDecimalForDb(ByVal value As String) As String
    Dim s As String = NormalizeMoneyText(value)
    If s = "" Then Return ""

    s = s.Replace("EUR", "").Replace("eur", "").Replace("Euro", "").Replace("euro", "")
    s = s.Replace(ChrW(160), "").Replace(ChrW(8239), "").Replace(" ", "").Replace("'", "")

    Dim comma As Integer = s.LastIndexOf(","c)
    Dim dot As Integer = s.LastIndexOf("."c)

    If comma >= 0 AndAlso dot >= 0 Then
        If comma > dot Then
            s = s.Replace(".", "").Replace(","c, "."c)
        Else
            s = s.Replace(",", "")
        End If
    ElseIf dot >= 0 Then
        s = NormalizeSingleDecimalSeparator(s, "."c)
    ElseIf comma >= 0 Then
        s = NormalizeSingleDecimalSeparator(s, ","c)
    End If

    Return s
End Function

Private Shared Function NormalizeSingleDecimalSeparator(ByVal value As String, ByVal separator As Char) As String
    Dim parts() As String = value.Split(separator)
    If parts.Length <= 1 Then Return value

    Dim last As String = parts(parts.Length - 1)

    If parts.Length > 2 Then
        If last.Length > 0 AndAlso last.Length <= 2 Then
            Return JoinAllButLast(parts) & "." & last
        End If

        Return String.Join("", parts)
    End If

    If last.Length = 3 Then
        Return parts(0) & last
    End If

    If separator = ","c Then
        Return parts(0) & "." & last
    End If

    Return value
End Function

Private Shared Function JoinAllButLast(ByVal parts() As String) As String
    Dim output As String = ""
    For i As Integer = 0 To parts.Length - 2
        output &= parts(i)
    Next
    Return output
End Function

Protected Function IsCheckoutStepVisible() As Boolean
    Return tOrdine IsNot Nothing AndAlso tOrdine.Visible
End Function

Protected Function IsCartEmptyState() As Boolean
    Return Not _cartHasItems
End Function

Protected Function IsCheckoutConfirmStep() As Boolean
    Return IsCheckoutStepVisible() AndAlso String.Equals(Convert.ToString(Session(SessCheckoutStep)), "confirm", StringComparison.Ordinal)
End Function

Private Sub SetCheckoutStep(ByVal stepName As String)
    If String.Equals(stepName, "confirm", StringComparison.OrdinalIgnoreCase) Then
        Session(SessCheckoutStep) = "confirm"
    ElseIf String.Equals(stepName, "checkout", StringComparison.OrdinalIgnoreCase) Then
        Session(SessCheckoutStep) = "checkout"
    Else
        Session(SessCheckoutStep) = "cart"
    End If
End Sub

Protected Function CheckoutStatusBarClass() As String
    If IsCheckoutConfirmStep() Then Return "end"
    Return If(IsCheckoutStepVisible(), "next", "first")
End Function

Protected Function CheckoutStepTextClass(ByVal stepNumber As Integer) As String
    If IsCheckoutConfirmStep() Then
        Return If(stepNumber = 3, "text-secondary link body-text-3", "link body-text-3")
    End If
    If IsCheckoutStepVisible() Then
        Return If(stepNumber = 2, "text-secondary link body-text-3", "link body-text-3")
    End If
    Return If(stepNumber = 1, "text-secondary body-text-3", "link-secondary body-text-3")
End Function

Protected Function CheckoutStepAria(ByVal stepNumber As Integer) As String
    If (Not IsCheckoutStepVisible() AndAlso stepNumber = 1) _
        OrElse (IsCheckoutStepVisible() AndAlso Not IsCheckoutConfirmStep() AndAlso stepNumber = 2) _
        OrElse (IsCheckoutConfirmStep() AndAlso stepNumber = 3) Then
        Return "aria-current=""step"""
    End If
    Return ""
End Function


' === HARDENING HELPERS (VB2012 safe) ===
Private Const CHECKOUT_TOKEN_PURPOSE As String = "KeepStore.OrderCheckout.Idempotency.V1"
Private Const CHECKOUT_SUBMIT_CSRF_PURPOSE As String = "KeepStore.OrderCheckout.SubmitCsrf.V1"
Private Const CHECKOUT_SUBMIT_VALIDATION_GROUP As String = "checkoutSubmit"
Private Const CHECKOUT_REQUEST_VIEWSTATE_KEY As String = "CheckoutRequestId"
' Impronta della bozza d'ordine che la pagina di conferma sta mostrando (unica per ogni sigillatura).
Private Const CHECKOUT_SHOWN_DRAFT_VIEWSTATE_KEY As String = "CheckoutShownDraft"
Private Const CheckoutConditionsChangedMessage As String = "Le condizioni dell'ordine sono cambiate (consegna, pagamento o importi). Controlla il riepilogo aggiornato e invia di nuovo l'ordine."
Private _postedShownDraftKeyCaptured As Boolean
Private _postedShownDraftKey As String = ""

' L'impronta arrivata dal browser con questa richiesta: letta una sola volta, prima che la pagina la riscriva.
Private Function CapturePostedShownDraftKey() As String
    If Not _postedShownDraftKeyCaptured Then
        _postedShownDraftKey = Convert.ToString(ViewState(CHECKOUT_SHOWN_DRAFT_VIEWSTATE_KEY), CultureInfo.InvariantCulture)
        If _postedShownDraftKey Is Nothing Then _postedShownDraftKey = ""
        _postedShownDraftKeyCaptured = True
    End If
    Return _postedShownDraftKey
End Function

' Vero se le due bozze descrivono lo stesso ordine: scelte, politica di pagamento, carrello e ogni importo.
' Date, id della richiesta e impronta completa cambiano a ogni sigillatura e non si confrontano.
Private Shared Function HasSameCheckoutConditions(ByVal shown As CheckoutDraftState, ByVal current As CheckoutDraftState) As Boolean
    If shown Is Nothing OrElse current Is Nothing Then Return False
    Dim same As Func(Of String, String, Boolean) =
        Function(a As String, b As String) String.Equals(If(a, ""), If(b, ""), StringComparison.Ordinal)
    Return shown.TipoDocumentiId = current.TipoDocumentiId AndAlso
           shown.BillingAddressId = current.BillingAddressId AndAlso
           shown.ShippingAddressId = current.ShippingAddressId AndAlso
           shown.DeliveryMethodId = current.DeliveryMethodId AndAlso
           shown.PaymentMethodId = current.PaymentMethodId AndAlso
           shown.PaymentOnline = current.PaymentOnline AndAlso
           shown.ConfirmBeforePayment = current.ConfirmBeforePayment AndAlso
           shown.AllowLaterPayment = current.AllowLaterPayment AndAlso
           shown.SendEmailBeforePayment = current.SendEmailBeforePayment AndAlso
           shown.InsuranceSelected = current.InsuranceSelected AndAlso
           same(shown.Notes, current.Notes) AndAlso
           same(shown.CouponCode, current.CouponCode) AndAlso
           shown.CouponTaxableTotal = current.CouponTaxableTotal AndAlso
           shown.CouponVatId = current.CouponVatId AndAlso
           shown.CouponVatValue = current.CouponVatValue AndAlso
           shown.CouponRounding = current.CouponRounding AndAlso
           shown.ReverseChargeVat = current.ReverseChargeVat AndAlso
           shown.CarrierVat = current.CarrierVat AndAlso
           same(shown.CouponFingerprint, current.CouponFingerprint) AndAlso
           same(shown.CartFingerprint, current.CartFingerprint) AndAlso
           same(shown.OptionsFingerprint, current.OptionsFingerprint) AndAlso
           same(shown.CommercialProfileFingerprint, current.CommercialProfileFingerprint) AndAlso
           shown.Subtotal = current.Subtotal AndAlso
           shown.Vat = current.Vat AndAlso
           shown.ShippingCost = current.ShippingCost AndAlso
           shown.InsuranceCost = current.InsuranceCost AndAlso
           shown.PaymentCost = current.PaymentCost AndAlso
           shown.Discount = current.Discount AndAlso
           shown.DiscountVat = current.DiscountVat AndAlso
           shown.Total = current.Total
End Function
Private Const CART_UPDATE_REQUEST_VIEWSTATE_KEY As String = "CartUpdateRequestId"
Private Const SessCheckoutStep As String = "CartCheckoutStep"
Private Const CartEditorLockMessage As String = "Completa o annulla la modifica dell'indirizzo prima di continuare con il checkout."
Private Const OrderNotesMaxLength As Integer = 255
Private Const OrderNotesLimitMessage As String = "Le note dell'ordine superano il limite massimo di 255 caratteri. Riduci il testo e riprova."
Private Const CheckoutTechnicalErrorMessage As String = "Non è stato possibile inviare l'ordine. Il carrello è rimasto invariato. Riprova tra qualche istante; se il problema continua, contatta l'assistenza."

Private Class CityRegistryAddressOption
    Public Property Cap As String
    Public Property Citta As String
    Public Property Provincia As String
End Class

Private Function GenerateCheckoutToken() As String
    Dim loginId As Long = GetLoginIdSafe(0)
    If loginId <= 0 Then Throw New InvalidOperationException("Authenticated checkout is required.")
    Dim orderIdentity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
    If orderIdentity Is Nothing OrElse orderIdentity.LoginId <> loginId Then
        Throw New InvalidOperationException("Authenticated storefront checkout context is not valid.")
    End If
    Dim requestId As String = Convert.ToString(ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture)
    Dim normalizedRequestId As String = String.Empty
    If Not OrderDurableIdempotencyService.TryNormalizeRequestId(requestId, normalizedRequestId) OrElse
       CheckoutFailureRecoveryService.IsRetiredRequest(HttpContext.Current, normalizedRequestId) Then
        normalizedRequestId = OrderDurableIdempotencyService.CreateRequestId()
        ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY) = normalizedRequestId
    End If
    Dim draft As CheckoutDraftState = Nothing
    If Not CheckoutDraftService.TryRead(
        HttpContext.Current, orderIdentity, normalizedRequestId, String.Empty, draft) Then
        Throw New InvalidOperationException("Authoritative checkout draft is not available.")
    End If
    Dim payloadFingerprint As String = draft.PayloadFingerprint
    Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
        connection.Open()
        If Not OrderStorefrontContext.VerifyAccount(connection, Nothing, orderIdentity) Then
            Throw New InvalidOperationException("Authenticated storefront checkout context is not valid.")
        End If

        ' A ViewState restored from a page rendered before an already completed
        ' checkout must not reuse that durable key for a new cart.
        Dim existing As OrderDurableIdempotencyRecord =
            OrderDurableIdempotencyService.TryReadCompleted(
                connection, normalizedRequestId, loginId, orderIdentity.CompanyId)
        If existing IsNot Nothing AndAlso
           (existing.Status = OrderDurableClaimStatus.CompletedReplay OrElse
            existing.Status = OrderDurableClaimStatus.RetryRequired) Then
            normalizedRequestId = OrderDurableIdempotencyService.CreateRequestId()
            ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY) = normalizedRequestId
        End If

        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "07-request-id", "ready")
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "08-storefront-context", "resolved")

        Dim resolvedAddress As CheckoutAddressSnapshot = Nothing
        If Not CheckoutAddressService.TryResolve(
            connection, Nothing, orderIdentity, draft.ShippingAddressId, resolvedAddress) Then
            Throw New InvalidOperationException("Authoritative shipping address is not valid.")
        End If
    End Using
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, normalizedRequestId, "06-token-fingerprint", "ready")

    Dim payload As String = "v4|" & normalizedRequestId & "|" &
        orderIdentity.DatabaseScopeKey & "|" &
        orderIdentity.CompanyId.ToString(CultureInfo.InvariantCulture) & "|" &
        loginId.ToString(CultureInfo.InvariantCulture) & "|" &
        DateTime.UtcNow.Ticks.ToString(CultureInfo.InvariantCulture) & "|" &
        payloadFingerprint & "|" & draft.Fingerprint
    If String.IsNullOrEmpty(payload) Then
        Throw New InvalidOperationException("Checkout token payload is not available.")
    End If
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, normalizedRequestId, "order-token-payload", "ready", Nothing,
        "not-claimed", "none", "BuildOrderToken")

    Dim protectedBytes() As Byte = Nothing
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, normalizedRequestId, "order-token-protect", "entered", Nothing,
        "not-claimed", "none", "BuildOrderToken")
    Dim clearBytes() As Byte = Encoding.UTF8.GetBytes(payload)
    Try
        protectedBytes = System.Web.Security.MachineKey.Protect(
            clearBytes, CHECKOUT_TOKEN_PURPOSE)
    Catch ex As Exception
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "order-token-protect", "failure", ex,
            "not-claimed", "none", "BuildOrderToken")
        Throw
    Finally
        Array.Clear(clearBytes, 0, clearBytes.Length)
    End Try
    If protectedBytes Is Nothing OrElse protectedBytes.Length = 0 Then
        Dim protectionFailure As New InvalidOperationException("Checkout token protection failed.")
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "order-token-protect", "failure", protectionFailure,
            "not-claimed", "none", "BuildOrderToken")
        Throw protectionFailure
    End If
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, normalizedRequestId, "order-token-protect", "passed", Nothing,
        "not-claimed", "none", "ProtectOrderToken")

    Dim b64 As String = Convert.ToBase64String(protectedBytes)
    b64 = b64.Replace("+"c, "-"c).Replace("/"c, "_"c).TrimEnd("="c)
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, normalizedRequestId, "order-token-encode", "passed", Nothing,
        "not-claimed", "none", "EncodeOrderToken")
    Return b64
End Function

' Aliquota IVA del buono: la STESSA espressione che l'ordine riceve in Ordine_BuonoScontoValoreIva.
' Usata per lo scorporo mostrato, per gli ingressi di Carrello_Totali e per la sessione dell'ordine.
Private Function ResolveCouponVatValue() As Double
    Return preleva_ValoreIva(GetSessionInt("Iva_Utente", -1))
End Function

' Stessa condizione che usa ordine.aspx.vb prima di chiamare Carrello_Documento (costi azzerati per il coupon-articolo).
Private Function IsCouponArticleOrder() As Boolean
    Return Session("Coupon_idArticolo") IsNot Nothing AndAlso GetSessionInt("Coupon_idArticolo", 0) > 0
End Function

' Legge merce, IVA e totale dalla routine Carrello_Totali con gli STESSI ingressi che l'ordine passera a
' Carrello_Documento (etichette e sessione normalizzate come in StoreCheckoutOrderSession). Mai un valore
' calcolato dal web: NotApplicable per il carrello anonimo (la routine e per LoginId), Unavailable per ogni guasto.
Private Function TryReadDbTotals(ByVal includePayment As Boolean,
                                 ByVal includeCoupon As Boolean,
                                 ByVal includeRounding As Boolean,
                                 ByRef result As CartTotalsResult) As CartTotalsOutcome
    result = Nothing
    Dim model As CartAuthoritativeReadModel = CartAuthoritativeReadModel.GetCurrent(HttpContext.Current)
    If model Is Nothing OrElse Not model.IsAuthenticated OrElse model.LoginId <= 0 Then Return CartTotalsOutcome.NotApplicable
    If Not model.LoadSucceeded Then Return CartTotalsOutcome.Unavailable

    Dim couponTaxable As Decimal = 0D
    Dim couponVatValue As Decimal = 0D
    If includeCoupon Then
        couponTaxable = ParseDecimalForDb(If(lblBuonoSconto Is Nothing, Nothing, lblBuonoSconto.Text), 0D)
        If couponTaxable <> 0D Then couponVatValue = CDec(ResolveCouponVatValue())
    End If

    Dim input As CartTotalsInput = CartTotalsInput.ForOrder(
        model.LoginId,
        ParseDecimalForDb(If(lblSpeseAss Is Nothing, Nothing, lblSpeseAss.Text), 0D),
        ParseDecimalForDb(If(lblSpeseSped Is Nothing, Nothing, lblSpeseSped.Text), 0D),
        If(includePayment, ParseDecimalForDb(If(lblPagamento Is Nothing, Nothing, lblPagamento.Text), 0D), 0D),
        If(includeRounding, ParseDecimalForDb(Session("Coupon_Arrotondamento"), 0D), 0D),
        CInt(ParseDecimalForDb(Session("AbilitatoIvaReverseCharge"), 0D)),
        ParseDecimalForDb(Session("Iva_Vettori"), 0D),
        couponTaxable,
        couponVatValue,
        IsCouponArticleOrder())
    If CartTotalsService.TryCompute(input, result, HttpContext.Current) Then Return CartTotalsOutcome.Ok
    Return CartTotalsOutcome.Unavailable
End Function

' Imposta IVA e totale mostrati con i valori del database. Se non disponibili mostra un segnaposto (mai zero)
' e segna lo stato: la bozza di checkout non si sigilla (TryCaptureAuthoritativeCheckoutDraft).
Private Sub ApplyDbTotalsToLabels()
    Dim totals As CartTotalsResult = Nothing
    Select Case TryReadDbTotals(True, True, True, totals)
        Case CartTotalsOutcome.Ok
            lblIva.Text = FormatCurrencyIt(CDbl(totals.Iva))
            lblTotale.Text = FormatCurrencyIt(CDbl(totals.Totale))
            Session("Calcolo_Iva") = lblIva.Text
        Case CartTotalsOutcome.Unavailable
            _cartTotalsUnavailable = True
            lblIva.Text = CartTotalsPlaceholder
            lblTotale.Text = CartTotalsPlaceholder
            Session("Calcolo_Iva") = Nothing
    End Select
End Sub

Private Function BuildCheckoutPayloadFingerprint(ByVal connection As MySqlConnection,
                                                  ByVal transaction As MySqlTransaction,
                                                  ByVal identity As OrderStorefrontIdentity,
                                                  ByVal lockCart As Boolean) As String
    Dim optionsFingerprint As String = OrderDurableIdempotencyService.ComputePayloadFingerprint(
        GetSessionInt("Ordine_TipoDoc", 0),
        GetSessionInt("Ordine_Pagamento", 0),
        GetSessionInt("Ordine_Vettore", 0),
        ParseDecimalForDb(Session("Ordine_SpeseSped"), 0D),
        ParseDecimalForDb(Session("Ordine_SpeseAss"), 0D),
        ParseDecimalForDb(Session("Ordine_SpesePag"), 0D),
        GetSessionInt("Ordine_Pagamento_OnLine", 0),
        GetSessionInt("Ordine_ConfermaOrdinePrimaPagamento", 1),
        GetSessionInt("Ordine_PermettiPagamentoSuccessivo", 1),
        GetSessionInt("Ordine_InviaEmailOrdinePrimaPagamento", 1),
        GetSessionInt("SCEGLIINDIRIZZO", 0),
        Convert.ToString(Session("NoteDocumento")),
        FingerprintDbValue(Session("Ordine_DescrizioneBuonoSconto")),
        FingerprintDbValue(Session("Ordine_TotaleBuonoScontoImponibile")),
        FingerprintDbValue(Session("Ordine_CodiceBuonoSconto")),
        FingerprintDbValue(Session("Ordine_BuonoScontoIdIva")),
        FingerprintDbValue(Session("Ordine_BuonoScontoValoreIva")),
        FingerprintDbValue(Session("Coupon_Arrotondamento")),
        FingerprintDbValue(Session("AbilitatoIvaReverseCharge")),
        FingerprintDbValue(Session("Iva_Vettori")))
    Dim cartFingerprint As String = OrderDurableIdempotencyService.ComputeCartFingerprint(
        connection, transaction, identity.LoginId, lockCart)
    Return OrderStorefrontContext.BuildCheckoutFingerprint(
        identity, GetSessionInt("Ordine_TipoDoc", 0), optionsFingerprint, cartFingerprint)
End Function

Private Function FingerprintDbValue(ByVal value As Object) As Object
    If value Is Nothing OrElse value Is DBNull.Value Then Return DBNull.Value
    Return value
End Function

Private Sub StoreCheckoutOrderSession(ByVal tipoDocumento As Integer, ByVal documento As String)
    Session("Ordine_TipoDoc") = tipoDocumento
    Session("Ordine_Documento") = documento
    Session("Ordine_Pagamento") = SafeIntFromDb(If(tbPagamenti Is Nothing, "", tbPagamenti.Text), 0)
    StorePaymentPolicySession(GetSessionInt("Ordine_Pagamento", 0))
    Session("Ordine_BancaSellaGestPay_ShopId") = If(tbShopIdGestPay Is Nothing, "", tbShopIdGestPay.Text)
    Session("Ordine_Vettore") = SafeIntFromDb(If(tbVettoriId Is Nothing, "", tbVettoriId.Text), 0)
    Session("Ordine_SpeseSped") = ParseDecimalForDb(If(lblSpeseSped Is Nothing, Nothing, lblSpeseSped.Text), 0D)
    Session("Ordine_SpeseAss") = ParseDecimalForDb(If(lblSpeseAss Is Nothing, Nothing, lblSpeseAss.Text), 0D)
    Session("Ordine_SpesePag") = ParseDecimalForDb(If(lblPagamento Is Nothing, Nothing, lblPagamento.Text), 0D)
    Session("Ordine_Totale_Documento") = ParseDecimalForDb(If(lblTotale Is Nothing, Nothing, lblTotale.Text), 0D)

    Dim couponTaxable As Decimal = ParseDecimalForDb(If(lblBuonoSconto Is Nothing, Nothing, lblBuonoSconto.Text), 0D)
    Dim couponVat As Decimal = ParseDecimalForDb(If(lblBuonoScontoIVA Is Nothing, Nothing, lblBuonoScontoIVA.Text), 0D)
    If couponTaxable + couponVat <> 0D Then
        Dim description1 As String = String.Empty
        Dim description2 As String = String.Empty
        If GV_BuoniSconti IsNot Nothing AndAlso GV_BuoniSconti.Rows.Count > 0 Then
            Dim row As GridViewRow = GV_BuoniSconti.Rows(0)
            Dim label1 As Label = TryCast(row.FindControl("lbl_Descrizione1_BuonoSconto"), Label)
            Dim label2 As Label = TryCast(row.FindControl("lbl_Descrizione2_BuonoSconto"), Label)
            If label1 IsNot Nothing Then description1 = label1.Text
            If label2 IsNot Nothing Then description2 = label2.Text
        End If
        Session("Ordine_DescrizioneBuonoSconto") =
            (description1 & " " & description2).Trim() &
            " per un valore di " & FormatCurrencyIt(CDbl(couponTaxable + couponVat)) &
            " Codice Applicato: " & If(TB_BuonoSconto Is Nothing, "", TB_BuonoSconto.Text)
        Session("Ordine_TotaleBuonoSconto") = couponTaxable + couponVat
        Session("Ordine_TotaleBuonoScontoImponibile") = couponTaxable
        Session("Ordine_BuonoScontoIdIva") = preleva_IdIva(GetSessionInt("Iva_Utente", -1))
        Session("Ordine_BuonoScontoValoreIva") = ResolveCouponVatValue()
        Session("Ordine_CodiceBuonoSconto") = If(TB_BuonoSconto Is Nothing, "", TB_BuonoSconto.Text)
    Else
        Session("Ordine_DescrizioneBuonoSconto") = String.Empty
        Session("Ordine_TotaleBuonoSconto") = 0D
        Session("Ordine_TotaleBuonoScontoImponibile") = 0D
        Session("Ordine_BuonoScontoIdIva") = -1
        Session("Ordine_BuonoScontoValoreIva") = 0D
        Session("Ordine_CodiceBuonoSconto") = String.Empty
    End If
    Session("NoteDocumento") = If(txtNoteSpedizione Is Nothing, "", CleanCartAddressInput(txtNoteSpedizione.Text))
End Sub

Private Function TryCaptureAuthoritativeCheckoutDraft(ByVal tipoDocumento As Integer,
                                                      ByRef draft As CheckoutDraftState,
                                                      ByRef failureReason As CheckoutFailureReason) As Boolean
    draft = Nothing
    failureReason = CheckoutFailureReason.CartInvalid
    EnsureCheckoutRequestId()
    Dim requestId As String = CurrentCheckoutRequestId()
    Dim normalizedRequestId As String = String.Empty
    If Not OrderDurableIdempotencyService.TryNormalizeRequestId(requestId, normalizedRequestId) Then Return False

    Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
    If identity Is Nothing OrElse Not identity.IsComplete Then Return False
    Dim deliveryId As Integer = GetSessionInt("Ordine_Vettore", 0)
    Dim paymentId As Integer = GetSessionInt("Ordine_Pagamento", 0)
    Dim shippingAddressId As Integer = GetCartShippingAddressId()

    If Not _shippingEligibilityRebuiltThisRequest OrElse
       Not _shippingSelectionValidatedThisRequest OrElse
       deliveryId = 0 OrElse deliveryId <> _validatedDeliveryIdThisRequest OrElse
       tbVettoriId Is Nothing OrElse SafeIntFromDb(tbVettoriId.Text, 0) <> deliveryId Then
        failureReason = CheckoutFailureReason.ShippingMethodMissing
        Return False
    End If

    Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
        connection.Open()
        If Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Return False
        Dim commercialProfileFingerprint As String = CheckoutDraftService.ComputeCommercialProfileFingerprint(
            StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current), identity)
        If String.IsNullOrEmpty(commercialProfileFingerprint) Then
            failureReason = CheckoutFailureReason.CartChanged
            Return False
        End If
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "VerifyAccount", "passed", Nothing,
            "not-claimed", "none", "VerifyAccount")

        Dim address As CheckoutAddressSnapshot = Nothing
        If Not CheckoutAddressService.TryResolve(connection, Nothing, identity, shippingAddressId, address) Then
            failureReason = CheckoutFailureReason.ShippingAddressInvalid
            CheckoutFailureRecoveryService.TracePhase(
                HttpContext.Current, normalizedRequestId, "ValidateAddress", "rejected", Nothing,
                "not-claimed", "none", "VerifyAccount")
            Return False
        End If
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "ValidateAddress", "passed", Nothing,
            "not-claimed", "none", "ValidateAddress")
        If Not IsAuthoritativeDeliveryValid(connection, identity, deliveryId) Then
            failureReason = CheckoutFailureReason.ShippingMethodMissing
            CheckoutFailureRecoveryService.TracePhase(
                HttpContext.Current, normalizedRequestId, "ValidateDelivery", "rejected", Nothing,
                "not-claimed", "none", "ValidateAddress")
            Return False
        End If
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "ValidateDelivery", "passed", Nothing,
            "not-claimed", "none", "ValidateDelivery")
        If Not IsAuthoritativePaymentValid(connection, identity, paymentId) Then
            failureReason = CheckoutFailureReason.PaymentMethodMissing
            CheckoutFailureRecoveryService.TracePhase(
                HttpContext.Current, normalizedRequestId, "ValidatePayment", "rejected", Nothing,
                "not-claimed", "none", "ValidateDelivery")
            Return False
        End If
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "ValidatePayment", "passed", Nothing,
            "not-claimed", "none", "ValidatePayment")

        ' CHECKOUT-COD-CARRIER-SERVER-CHECK-1A: il contrassegno si sigilla solo se il vettore scelto lo offre (lettura dal database,
        ' indipendente dallo stato dei controlli della pagina).
        If Not CheckoutDraftService.IsCashOnDeliveryCompatible(connection, Nothing, identity.CompanyId, paymentId, deliveryId) Then
            failureReason = CheckoutFailureReason.CashOnDeliveryNotOffered
            Return False
        End If

        ' PAYMENT-PAY-FIRST-BY-FLAG-1A: tipo di pagamento e flag della bozza vengono da una lettura autorevole per id e azienda (errore = nessuna bozza,
        ' mai valori presunti). Con flag 0 su un metodo per cui il sito non sa pagare prima, l'ordine non parte: il cliente sceglie un altro metodo.
        Dim paymentPolicy As PaymentPolicySnapshot = Nothing
        If Not KeepStoreOrderBeforePaymentPolicy.TryRead(connection, Nothing, identity.CompanyId, paymentId, paymentPolicy) Then
            failureReason = CheckoutFailureReason.TechnicalTransient
            Return False
        End If
        Session("Ordine_Pagamento_OnLine") = paymentPolicy.OnLine
        Session("Ordine_ConfermaOrdinePrimaPagamento") = paymentPolicy.ConfirmBeforePayment
        Session("Ordine_PermettiPagamentoSuccessivo") = paymentPolicy.AllowLaterPayment
        Session("Ordine_InviaEmailOrdinePrimaPagamento") = paymentPolicy.SendEmailBeforePayment
        If KeepStoreOrderBeforePaymentPolicy.Decide(paymentPolicy.OnLine, paymentPolicy.ConfirmBeforePayment, tipoDocumento,
               PayPalPayFirstPolicy.HasCoupon(Convert.ToString(Session("Coupon_Codice_Controllo")), GetSessionInt("Coupon_idArticolo", 0))) = OrderBeforePaymentDecision.NotSupported Then
            failureReason = CheckoutFailureReason.PaymentMethodNotAllowed
            Return False
        End If

        Dim shippingCost As Decimal = ParseDecimalForDb(Session("Ordine_SpeseSped"), 0D)
        Dim insuranceCost As Decimal = ParseDecimalForDb(Session("Ordine_SpeseAss"), 0D)
        Dim paymentCost As Decimal = ParseDecimalForDb(Session("Ordine_SpesePag"), 0D)
        Dim discount As Decimal = ParseDecimalForDb(If(lblBuonoSconto Is Nothing, Nothing, lblBuonoSconto.Text), 0D)
        Dim discountVat As Decimal = ParseDecimalForDb(If(lblBuonoScontoIVA Is Nothing, Nothing, lblBuonoScontoIVA.Text), 0D)

        ' Merce, IVA e totale della bozza = valori del database (Carrello_Totali) calcolati con gli STESSI ingressi
        ' sigillati nella bozza, cioe quelli che l'ordine passera a Carrello_Documento. Il web non somma ne arrotonda.
        If _cartTotalsUnavailable Then
            failureReason = CheckoutFailureReason.TechnicalTransient
            Return False
        End If
        Dim totalsInput As CartTotalsInput = CartTotalsInput.ForOrder(
            identity.LoginId,
            insuranceCost,
            shippingCost,
            paymentCost,
            ParseDecimalForDb(Session("Coupon_Arrotondamento"), 0D),
            CInt(ParseDecimalForDb(Session("AbilitatoIvaReverseCharge"), 0D)),
            ParseDecimalForDb(Session("Iva_Vettori"), 0D),
            ParseDecimalForDb(Session("Ordine_TotaleBuonoScontoImponibile"), 0D),
            ParseDecimalForDb(Session("Ordine_BuonoScontoValoreIva"), 0D),
            IsCouponArticleOrder())
        Dim dbTotals As CartTotalsResult = Nothing
        If Not CartTotalsService.TryCompute(totalsInput, dbTotals, HttpContext.Current) Then
            failureReason = CheckoutFailureReason.TechnicalTransient
            Return False
        End If
        ' Il totale mostrato deve coincidere al centesimo con quello del database per gli stessi ingressi:
        ' altrimenti il riepilogo va riletto prima di chiedere una nuova conferma.
        Dim shownTotal As Decimal = ParseDecimalForDb(Session("Ordine_Totale_Documento"), 0D)
        If shownTotal <> dbTotals.Totale Then
            failureReason = CheckoutFailureReason.CartChanged
            Return False
        End If
        Dim subtotal As Decimal = dbTotals.Merce
        Dim vat As Decimal = dbTotals.Iva
        Dim total As Decimal = dbTotals.Totale

        Dim couponFingerprint As String = OrderDurableIdempotencyService.ComputePayloadFingerprint(
            FingerprintDbValue(Session("Ordine_DescrizioneBuonoSconto")),
            FingerprintDbValue(Session("Ordine_TotaleBuonoScontoImponibile")),
            FingerprintDbValue(Session("Ordine_CodiceBuonoSconto")),
            FingerprintDbValue(Session("Ordine_BuonoScontoIdIva")),
            FingerprintDbValue(Session("Ordine_BuonoScontoValoreIva")),
            FingerprintDbValue(Session("Coupon_Arrotondamento")))
        Dim optionsFingerprint As String = OrderDurableIdempotencyService.ComputePayloadFingerprint(
            tipoDocumento, paymentId, deliveryId, shippingCost, insuranceCost, paymentCost,
            GetSessionInt("Ordine_Pagamento_OnLine", 0),
            GetSessionInt("Ordine_ConfermaOrdinePrimaPagamento", 1),
            GetSessionInt("Ordine_PermettiPagamentoSuccessivo", 1),
            GetSessionInt("Ordine_InviaEmailOrdinePrimaPagamento", 1),
            shippingAddressId, Convert.ToString(Session("NoteDocumento")),
            FingerprintDbValue(Session("Ordine_DescrizioneBuonoSconto")),
            FingerprintDbValue(Session("Ordine_TotaleBuonoScontoImponibile")),
            FingerprintDbValue(Session("Ordine_CodiceBuonoSconto")),
            FingerprintDbValue(Session("Ordine_BuonoScontoIdIva")),
            FingerprintDbValue(Session("Ordine_BuonoScontoValoreIva")),
            FingerprintDbValue(Session("Coupon_Arrotondamento")),
            FingerprintDbValue(Session("AbilitatoIvaReverseCharge")),
            FingerprintDbValue(Session("Iva_Vettori")))
        Dim cartFingerprint As String = OrderDurableIdempotencyService.ComputeCartFingerprint(
            connection, Nothing, identity.LoginId, False)
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "ValidateCart", "passed", Nothing,
            "not-claimed", "none", "ValidateCart")
        Dim payloadFingerprint As String = OrderStorefrontContext.BuildCheckoutFingerprint(
            identity, tipoDocumento, optionsFingerprint, cartFingerprint)
        Dim nowUtc As DateTime = DateTime.UtcNow
        draft = CheckoutDraftService.Seal(New CheckoutDraftState() With {
            .IssuedUtc = nowUtc,
            .ExpiresUtc = nowUtc.Add(CheckoutDraftService.Lifetime),
            .DatabaseScopeKey = identity.DatabaseScopeKey,
            .CompanyId = identity.CompanyId,
            .LoginId = identity.LoginId,
            .UtentiId = identity.UtentiId,
            .BillingAddressId = identity.UtentiId,
            .ShippingAddressId = shippingAddressId,
            .TipoDocumentiId = tipoDocumento,
            .DeliveryMethodId = deliveryId,
            .PaymentMethodId = paymentId,
            .PaymentOnline = GetSessionInt("Ordine_Pagamento_OnLine", 0),
            .ConfirmBeforePayment = GetSessionInt("Ordine_ConfermaOrdinePrimaPagamento", 1),
            .AllowLaterPayment = GetSessionInt("Ordine_PermettiPagamentoSuccessivo", 1),
            .SendEmailBeforePayment = GetSessionInt("Ordine_InviaEmailOrdinePrimaPagamento", 1),
            .InsuranceSelected = cbAssicurazione IsNot Nothing AndAlso cbAssicurazione.Checked,
            .Notes = Convert.ToString(Session("NoteDocumento")),
            .CouponCode = Convert.ToString(Session("Ordine_CodiceBuonoSconto")),
            .CouponDescription = Convert.ToString(Session("Ordine_DescrizioneBuonoSconto")),
            .CouponTaxableTotal = ParseDecimalForDb(Session("Ordine_TotaleBuonoScontoImponibile"), 0D),
            .CouponVatId = GetSessionInt("Ordine_BuonoScontoIdIva", -1),
            .CouponVatValue = ParseDecimalForDb(Session("Ordine_BuonoScontoValoreIva"), 0D),
            .CouponRounding = ParseDecimalForDb(Session("Coupon_Arrotondamento"), 0D),
            .ReverseChargeVat = ParseDecimalForDb(Session("AbilitatoIvaReverseCharge"), 0D),
            .CarrierVat = ParseDecimalForDb(Session("Iva_Vettori"), 0D),
            .CouponFingerprint = couponFingerprint,
            .CartFingerprint = cartFingerprint,
            .OptionsFingerprint = optionsFingerprint,
            .CommercialProfileFingerprint = commercialProfileFingerprint,
            .PayloadFingerprint = payloadFingerprint,
            .RequestId = normalizedRequestId,
            .Subtotal = subtotal,
            .Vat = vat,
            .ShippingCost = shippingCost,
            .InsuranceCost = insuranceCost,
            .PaymentCost = paymentCost,
            .Discount = discount,
            .DiscountVat = discountVat,
            .Total = total
        })
        CheckoutDraftService.Store(HttpContext.Current, draft)
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, normalizedRequestId, "ValidateDraft", "passed", Nothing,
            "not-claimed", "none", "ValidateFingerprint")
        Return True
    End Using
End Function

Private Function IsAuthoritativeDeliveryValid(ByVal connection As MySqlConnection,
                                              ByVal identity As OrderStorefrontIdentity,
                                              ByVal deliveryId As Integer) As Boolean
    If connection Is Nothing OrElse identity Is Nothing OrElse deliveryId = 0 Then Return False
    Const sql As String =
        "SELECT COUNT(DISTINCT id) FROM vettori " &
        "WHERE id=?id AND AziendeId=?aziendaId AND Abilitato=1 AND Web=1"
    Using command As New MySqlCommand(sql, connection)
        command.Parameters.Add("?id", MySqlDbType.Int32).Value = deliveryId
        command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = identity.CompanyId
        Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1
    End Using
End Function

Private Function TryBuildCurrentCartShippingSnapshot(ByRef snapshot As CurrentCartShippingSnapshot) As Boolean
    snapshot = Nothing
    _shippingSnapshotReadAttemptedThisRequest = True
    ' Revalidation can have populated the request cache before the shipping gate.
    CartAuthoritativeReadModel.Invalidate(HttpContext.Current)
    Dim cart As CartAuthoritativeReadModel = CartAuthoritativeReadModel.GetCurrent(HttpContext.Current)
    If cart Is Nothing OrElse Not cart.HasOwner OrElse Not cart.LoadSucceeded Then Return False
    Dim items As DataTable = cart.GetAllItems()
    Dim freeItems As DataTable = cart.GetFreeShippingItems()
    Dim standardItems As DataTable = cart.GetStandardItems()
    If items Is Nothing OrElse freeItems Is Nothing OrElse standardItems Is Nothing OrElse
       items.Rows.Count = 0 Then Return False
    Dim current As New CurrentCartShippingSnapshot() With {
        .HasItems = True, .AllItemsFreeShipping = standardItems.Rows.Count = 0
    }
    Dim checkedNet As Decimal = 0D
    Dim checkedGross As Decimal = 0D
    For Each row As DataRow In items.Rows
        Dim quantity As Decimal
        Dim amount As Decimal
        Dim grossAmount As Decimal
        Dim weight As Decimal
        If Not TryReadShippingColumn(row, "Qnt", quantity) OrElse quantity <= 0D OrElse
           Not TryReadShippingLineValue(row, "Importo", "Prezzo", amount) OrElse
           Not TryReadShippingLineValue(row, "ImportoIvato", "PrezzoIvato", grossAmount) OrElse
           Not TryReadShippingLineValue(row, "PesoRiga", "Peso", weight) OrElse weight < 0D Then Return False
        checkedNet += amount
        checkedGross += grossAmount
        current.TotalWeight += weight
    Next
    current.TotalNet = cart.TotalNet
    current.TotalGross = cart.TotalGross
    If current.TotalNet <> checkedNet OrElse current.TotalGross <> checkedGross Then Return False
    For Each row As DataRow In freeItems.Rows
        Dim amount As Decimal
        Dim grossAmount As Decimal
        If Not TryReadShippingLineValue(row, "Importo", "Prezzo", amount) OrElse
           Not TryReadShippingLineValue(row, "ImportoIvato", "PrezzoIvato", grossAmount) Then Return False
        current.FreeShippingNet += amount
        current.FreeShippingGross += grossAmount
    Next
    current.QualifyingNet = current.TotalNet - current.FreeShippingNet
    current.QualifyingGross = RoundShippingMoney(current.TotalGross - current.FreeShippingGross)
    snapshot = current
    Return True
End Function

Private Shared Function RoundShippingMoney(ByVal value As Decimal) As Decimal
    Return Math.Round(value, 2, MidpointRounding.AwayFromZero)
End Function

Private Function TryGetCurrentShippingSnapshot(ByRef snapshot As CurrentCartShippingSnapshot) As Boolean
    If _currentShippingSnapshot Is Nothing AndAlso Not _shippingSnapshotReadAttemptedThisRequest Then
        Try
            If Not TryBuildCurrentCartShippingSnapshot(_currentShippingSnapshot) Then Return False
        Catch
            _currentShippingSnapshot = Nothing
            Return False
        End Try
    End If
    snapshot = _currentShippingSnapshot
    Return snapshot IsNot Nothing AndAlso snapshot.HasItems
End Function

Private Function TryReadShippingColumn(ByVal row As DataRow, ByVal column As String,
                                       ByRef value As Decimal) As Boolean
    value = 0D
    If row Is Nothing OrElse row.Table Is Nothing OrElse Not row.Table.Columns.Contains(column) Then Return False
    Dim raw As Object = row(column)
    If TryReadDatabaseDecimal(raw, value) Then Return True
    If raw Is Nothing OrElse raw Is DBNull.Value Then Return False
    Return Decimal.TryParse(Convert.ToString(raw, CultureInfo.InvariantCulture),
                            NumberStyles.Float, CultureInfo.InvariantCulture, value)
End Function

Private Function TryReadShippingLineValue(ByVal row As DataRow, ByVal amountColumn As String,
                                          ByVal unitColumn As String, ByRef value As Decimal) As Boolean
    value = 0D
    If row Is Nothing OrElse row.Table Is Nothing Then Return False
    If row.Table.Columns.Contains(amountColumn) AndAlso Not row.IsNull(amountColumn) Then
        Return TryReadShippingColumn(row, amountColumn, value)
    End If
    Dim quantity As Decimal
    Dim unitValue As Decimal
    If Not TryReadShippingColumn(row, "Qnt", quantity) OrElse
       Not TryReadShippingColumn(row, unitColumn, unitValue) Then Return False
    value = quantity * unitValue
    Return True
End Function

Private Function IsCheckedDeliveryRow(ByVal grid As GridView, ByVal deliveryId As Integer,
                                      Optional ByVal selectMatchingRow As Boolean = False) As Boolean
    If grid Is Nothing OrElse deliveryId = 0 Then Return False
    For Each row As GridViewRow In grid.Rows
        Dim label As Label = TryCast(row.FindControl("lblId"), Label)
        Dim radio As Control = row.FindControl("rbSpedizione")
        If label IsNot Nothing AndAlso radio IsNot Nothing AndAlso
           SafeIntFromDb(label.Text, 0) = deliveryId AndAlso RbGetEnabled(radio) Then
            If selectMatchingRow Then RbSetChecked(radio, True)
            If RbGetChecked(radio) Then Return True
        End If
    Next
    Return False
End Function

Private Sub ClearCurrentDeliverySelection()
    _shippingSelectionValidatedThisRequest = False
    _validatedDeliveryIdThisRequest = 0
    For Each grid As GridView In New GridView() {gvVettoriPromo, gvVettori}
        If grid Is Nothing Then Continue For
        For Each row As GridViewRow In grid.Rows
            RbSetChecked(row.FindControl("rbSpedizione"), False)
        Next
    Next
    If rbSpedizioneGratis IsNot Nothing Then RbSetChecked(rbSpedizioneGratis, False)
    If tbVettoriId IsNot Nothing Then tbVettoriId.Text = "0"
    _carrierCodKnown = False
    _carrierCodPercent = 0D
    _carrierCodFixed = 0D
    _carrierCodMinimum = 0D
    _carrierChargesInvalid = False
End Sub

Private Function TryRebuildAndValidateCurrentDeliverySelection(ByVal requireExistingSelection As Boolean,
                                                              ByRef validatedDeliveryId As Integer) As Boolean
    validatedDeliveryId = 0
    If _shippingRebuildAttemptedThisRequest Then
        If Not _shippingSelectionValidatedThisRequest OrElse tbVettoriId Is Nothing OrElse
           SafeIntFromDb(tbVettoriId.Text, 0) <> _validatedDeliveryIdThisRequest Then Return False
        validatedDeliveryId = _validatedDeliveryIdThisRequest
        Return True
    End If
    _shippingRebuildAttemptedThisRequest = True
    Dim requestedId As Integer = SafeIntFromDb(If(tbVettoriId Is Nothing, "0", tbVettoriId.Text), 0)
    Dim selectedInGrid As Boolean = IsCheckedDeliveryRow(gvVettoriPromo, requestedId) OrElse
                                    IsCheckedDeliveryRow(gvVettori, requestedId)
    Dim selectedSpecial As Boolean = rbSpedizioneGratis IsNot Nothing AndAlso
                                    RbGetChecked(rbSpedizioneGratis) AndAlso
                                    requestedId = GetConfiguredSpecialFreeShippingCarrierId()
    Try
        If Not TryBuildCurrentCartShippingSnapshot(_currentShippingSnapshot) Then
            ClearCurrentDeliverySelection()
            Return False
        End If
        imponibile = CDbl(_currentShippingSnapshot.TotalNet)
        imponibile_gratis = CDbl(_currentShippingSnapshot.FreeShippingNet)
        pesoTotale = CDbl(_currentShippingSnapshot.TotalWeight)
        tbPeso.Text = _currentShippingSnapshot.TotalWeight.ToString(CultureInfo.CurrentCulture)
        lblImponibile.Text = FormatCurrencyIt(imponibile)
        Session("Imponibile") = _currentShippingSnapshot.QualifyingNet
        indice_riga_da_selezionare = -1
        cont_indice_riga = 0
        costo_promo_minimo = 0
        Selezionato_Vettore_Promo = 0
        gvVettoriPromo.DataBind()
        gvVettori.DataBind()
        _shippingEligibilityRebuiltThisRequest = True
        ApplyPromoCandidate(False)
        ClearCurrentDeliverySelection()

        Dim isSpecial As Boolean = _currentShippingSnapshot.AllItemsFreeShipping
        Dim hasRequestedSelection As Boolean = If(isSpecial, selectedSpecial, selectedInGrid)
        If requireExistingSelection AndAlso
           (requestedId = 0 OrElse Not hasRequestedSelection) Then Return False
        If isSpecial Then
            If Not requireExistingSelection Then requestedId = GetConfiguredSpecialFreeShippingCarrierId()
            If requestedId <> GetConfiguredSpecialFreeShippingCarrierId() OrElse
               (requireExistingSelection AndAlso Not selectedSpecial) Then Return False
            RbSetChecked(rbSpedizioneGratis, True)
        ElseIf Not IsCheckedDeliveryRow(gvVettoriPromo, requestedId, True) AndAlso
               Not IsCheckedDeliveryRow(gvVettori, requestedId, True) Then
            If requireExistingSelection Then Return False
            ApplyPromoCandidate(True)
            LeggiVettori(True)
            requestedId = SafeIntFromDb(tbVettoriId.Text, 0)
        End If

        Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
        Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            If identity Is Nothing OrElse Not identity.IsComplete OrElse
               Not IsAuthoritativeDeliveryValid(connection, identity, requestedId) Then
                ClearCurrentDeliverySelection()
                Return False
            End If
        End Using
        If isSpecial Then
            If Not ApplySpecialFreeShippingSelection() Then
                ClearCurrentDeliverySelection()
                Return False
            End If
        Else
            LeggiVettori(False)
        End If
        If _carrierChargesInvalid Then
            ClearCurrentDeliverySelection()
            Return False
        End If
        If SafeIntFromDb(tbVettoriId.Text, 0) <> requestedId Then
            ClearCurrentDeliverySelection()
            Return False
        End If
        _validatedDeliveryIdThisRequest = requestedId
        _shippingSelectionValidatedThisRequest = True
        validatedDeliveryId = requestedId
        Return True
    Catch ex As Exception
        ClearCurrentDeliverySelection()
        LogCheckoutSubmitFailure(ex, "shipping-rebuild")
        Return False
    End Try
End Function

Private Sub ShowCurrentShippingSelectionFailure()
    SetCheckoutStep("checkout")
    If tOrdine IsNot Nothing Then tOrdine.Visible = True
    ' La consegna non e piu valida: il riepilogo non deve mostrare gli importi del vettore che non c'e piu.
    ' Le routine dei vettori non girano piu in questa richiesta; pagamento e totali vengono ricalcolati dopo, da questi valori.
    ' L'assicurazione va scelta di nuovo: alla richiesta successiva il sito puo proporre un altro vettore.
    If lblSpeseSped IsNot Nothing Then lblSpeseSped.Text = FormatCurrencyIt(0D) ' consegna non valida
    If lblSpeseAss IsNot Nothing Then lblSpeseAss.Text = FormatCurrencyIt(0D) ' consegna non valida
    If lblAssicurazione IsNot Nothing Then lblAssicurazione.Text = FormatCurrencyIt(0D) ' consegna non valida
    If lblPagamento IsNot Nothing Then lblPagamento.Text = FormatCurrencyIt(0D)
    If cbAssicurazione IsNot Nothing Then cbAssicurazione.Checked = False ' consegna non valida
    _insuranceKnown = True ' consegna non valida
    _insuranceAvailable = False
    SetAddressSelectionMessage(CheckoutFailureRecoveryService.BuildUserMessage(
        CheckoutFailureReason.ShippingMethodMissing, String.Empty))
    ApplyCheckoutStepUi()
End Sub

Private Function IsAuthoritativePaymentValid(ByVal connection As MySqlConnection,
                                             ByVal identity As OrderStorefrontIdentity,
                                             ByVal paymentId As Integer) As Boolean
    If connection Is Nothing OrElse identity Is Nothing OrElse paymentId <= 0 Then Return False
    Const sql As String =
        "SELECT COUNT(DISTINCT id) AS MatchCount, MAX(COALESCE(OnLine,0)) AS PaymentOnline FROM vpagamentitipo " &
        "WHERE id=?id AND AziendeId=?aziendaId AND Abilitato=1 " &
        "AND CostoMassimo>=?total AND (Web=1 OR UtenteID=?utentiId)"
    Using command As New MySqlCommand(sql, connection)
        command.Parameters.Add("?id", MySqlDbType.Int32).Value = paymentId
        command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = identity.CompanyId
        command.Parameters.Add("?total", MySqlDbType.Decimal).Value = ParseDecimalForDb(Session("Ordine_Totale_Documento"), 0D)
        command.Parameters.Add("?utentiId", MySqlDbType.Int64).Value = identity.UtentiId
        Using reader As MySqlDataReader = command.ExecuteReader()
            If Not reader.Read() OrElse SafeIntFromDb(reader("MatchCount"), 0) <> 1 Then Return False
            If SafeIntFromDb(reader("PaymentOnline"), 0) <> PayPalPaymentState.PAYPAL_ONLINE_VALUE Then Return True
        End Using
    End Using

    Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(identity.CompanyId, paymentId)
    Return cfg IsNot Nothing AndAlso PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(HttpContext.Current, cfg)
End Function

Private Sub EnsureCheckoutRequestId()
    Dim current As String = Convert.ToString(ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture)
    Dim normalized As String = String.Empty
    If Not OrderDurableIdempotencyService.TryNormalizeRequestId(current, normalized) OrElse
       CheckoutFailureRecoveryService.IsRetiredRequest(HttpContext.Current, normalized) Then
        ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY) = OrderDurableIdempotencyService.CreateRequestId()
    End If
End Sub

Private Sub RedirectToOrdine()
    ' MachineKey-protected token carries the durable logical checkout request.
    Dim token As String = GenerateCheckoutToken()
    Session("Ordine_FromCheckout") = 1

    Dim url As String = VirtualPathUtility.ToAbsolute("~/ordine.aspx") & "?t=" & HttpUtility.UrlEncode(token)
    DispatchCheckoutProcessing(url)
End Sub

Private Sub EnsureCheckoutSubmitCsrfToken()
    If hfCheckoutSubmitToken Is Nothing OrElse Session Is Nothing Then Return

    Dim requestId As String = Convert.ToString(ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture)
    Dim normalizedRequestId As String = String.Empty
    If Not OrderDurableIdempotencyService.TryNormalizeRequestId(requestId, normalizedRequestId) Then
        hfCheckoutSubmitToken.Value = ""
        Return
    End If

    Dim clearBytes() As Byte = Nothing
    Dim protectedBytes() As Byte = Nothing
    Try
        Dim payload As String = "v1|" & Convert.ToString(Session.SessionID) & "|" &
            GetLoginIdSafe(0).ToString(CultureInfo.InvariantCulture) & "|" & normalizedRequestId
        clearBytes = Encoding.UTF8.GetBytes(payload)
        protectedBytes = System.Web.Security.MachineKey.Protect(clearBytes, CHECKOUT_SUBMIT_CSRF_PURPOSE)
        If protectedBytes Is Nothing OrElse protectedBytes.Length = 0 Then
            hfCheckoutSubmitToken.Value = ""
            Return
        End If
        hfCheckoutSubmitToken.Value = Convert.ToBase64String(protectedBytes).
            Replace("+"c, "-"c).Replace("/"c, "_"c).TrimEnd("="c)
    Catch ex As Exception
        hfCheckoutSubmitToken.Value = ""
        LogCheckoutSubmitFailure(ex, "csrf-token")
    Finally
        If clearBytes IsNot Nothing Then Array.Clear(clearBytes, 0, clearBytes.Length)
        If protectedBytes IsNot Nothing Then Array.Clear(protectedBytes, 0, protectedBytes.Length)
    End Try
End Sub

Private Function ValidateCheckoutSubmitCsrfToken() As Boolean
    If hfCheckoutSubmitToken Is Nothing OrElse Session Is Nothing Then Return False

    Dim protectedBytes() As Byte = Nothing
    Dim clearBytes() As Byte = Nothing
    Try
        Dim encoded As String = Convert.ToString(hfCheckoutSubmitToken.Value).Trim().
            Replace("-"c, "+"c).Replace("_"c, "/"c)
        Select Case encoded.Length Mod 4
            Case 0
            Case 2
                encoded &= "=="
            Case 3
                encoded &= "="
            Case Else
                Return False
        End Select

        protectedBytes = Convert.FromBase64String(encoded)
        clearBytes = System.Web.Security.MachineKey.Unprotect(protectedBytes, CHECKOUT_SUBMIT_CSRF_PURPOSE)
        If clearBytes Is Nothing OrElse clearBytes.Length = 0 Then Return False

        Dim requestId As String = Convert.ToString(ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture)
        Dim normalizedRequestId As String = String.Empty
        If Not OrderDurableIdempotencyService.TryNormalizeRequestId(requestId, normalizedRequestId) Then Return False
        Dim expected As String = "v1|" & Convert.ToString(Session.SessionID) & "|" &
            GetLoginIdSafe(0).ToString(CultureInfo.InvariantCulture) & "|" & normalizedRequestId
        Return String.Equals(Encoding.UTF8.GetString(clearBytes), expected, StringComparison.Ordinal)
    Catch
        Return False
    Finally
        If protectedBytes IsNot Nothing Then Array.Clear(protectedBytes, 0, protectedBytes.Length)
        If clearBytes IsNot Nothing Then Array.Clear(clearBytes, 0, clearBytes.Length)
    End Try
End Function

Private Sub RejectCheckoutSubmitCsrf()
    Response.Clear()
    Response.StatusCode = 403
    Response.StatusDescription = "Forbidden"
    Response.TrySkipIisCustomErrors = True
    Response.SuppressContent = True
    Context.ApplicationInstance.CompleteRequest()
End Sub

Private Sub RedirectToOrdineWithQuery(ByVal extraQuery As String)
    Dim token As String = GenerateCheckoutToken()
    Session("Ordine_FromCheckout") = 1

    Dim url As String = VirtualPathUtility.ToAbsolute("~/ordine.aspx") & "?t=" & HttpUtility.UrlEncode(token)
    If Not String.IsNullOrEmpty(extraQuery) Then
        If extraQuery.StartsWith("&") Then extraQuery = extraQuery.Substring(1)
        If extraQuery.StartsWith("?") Then extraQuery = extraQuery.Substring(1)
        url &= "&" & extraQuery
    End If
    DispatchCheckoutProcessing(url)
End Sub

Private Sub DispatchCheckoutProcessing(ByVal url As String)
    If String.IsNullOrWhiteSpace(url) OrElse Not UrlIsLocal(url) Then
        Dim redirectFailure As New InvalidOperationException("Checkout processing destination is not valid.")
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, CurrentCheckoutRequestId(), "17-processing-redirect", "failure", redirectFailure,
            "not-claimed", "none", "EncodeOrderToken")
        Throw redirectFailure
    End If

    Response.Clear()
    Response.StatusCode = 303
    Response.StatusDescription = "See Other"
    Response.TrySkipIisCustomErrors = True
    Response.RedirectLocation = url
    Response.Headers("Location") = url
    Response.SuppressContent = True
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, CurrentCheckoutRequestId(), "18-processing-redirect", "dispatched")
    Context.ApplicationInstance.CompleteRequest()
End Sub


Private Sub SafeRedirectLocal(ByVal url As String)
    If String.IsNullOrEmpty(url) Then
        Response.Redirect("default.aspx", True)
        Return
    End If

    If Not UrlIsLocal(url) Then
        Response.Redirect("default.aspx", True)
        Return
    End If

    Response.Redirect(url, True)
End Sub

Private Function ResolveContinueShoppingUrl() As String
    Dim normalized As String = StorefrontReturnUrlPolicy.NormalizeShoppingReturnUrl(HttpContext.Current, Convert.ToString(Session("Carrello_Pagina")))
    If normalized = String.Empty Then normalized = "/articoli.aspx"
    Return normalized
End Function

Private Sub CaptureContinueShoppingUrl()
    Dim referrer As String = String.Empty
    Try
        If Request IsNot Nothing AndAlso Request.UrlReferrer IsNot Nothing Then referrer = Request.UrlReferrer.AbsoluteUri
    Catch
    End Try

    Dim normalized As String = StorefrontReturnUrlPolicy.FirstValidShoppingReturnUrl(
        HttpContext.Current,
        Convert.ToString(Request.QueryString("ReturnUrl")),
        referrer,
        Convert.ToString(Session("Carrello_Pagina")))
    If normalized = String.Empty Then normalized = "/articoli.aspx"
    Session("Carrello_Pagina") = normalized
End Sub

Private Function UrlIsLocal(ByVal url As String) As Boolean
    ' Minimal local-url check compatible with .NET 4.0
    If String.IsNullOrEmpty(url) Then Return False
    If url.StartsWith("/") Then
        If url.StartsWith("//") OrElse url.StartsWith("/\") Then Return False
        Return True
    End If
    If url.StartsWith("~/") Then Return True
    Return False
End Function



' === MARKUP HELPERS (migrated from inline <script runat="server"> blocks) ===
Protected Function stampa_iva_applicata(ByVal DescrizioneEsenzioneIva As String, ByVal DescrizioneIvaRC As String) As String
    If Not String.IsNullOrEmpty(DescrizioneIvaRC) Then
        Return DescrizioneIvaRC
    End If
    Return If(DescrizioneEsenzioneIva, "")
End Function

Protected Function controllaLunghezzaTesto(ByVal testo As Object, ByVal lunghezza As Integer) As String
    Dim s As String = If(testo Is Nothing OrElse testo Is DBNull.Value, "", testo.ToString())
    If lunghezza <= 0 Then Return s
    If s.Length > lunghezza Then
        Return Left(s, lunghezza) & "..."
    End If
    Return s
End Function

Protected Function FormatManagedPromoThreshold(ByVal value As Object) As String
    Dim threshold As Decimal
    If Not TryReadDatabaseDecimal(value, threshold) OrElse threshold <= 0D Then Return "—"
    Return UiPriceFormatter.FormatStorefrontValue(RoundShippingMoney(threshold))
End Function

Protected Function mancano_ancora(ByVal managedThreshold As Object, ByVal fixedCost As Object,
                                 ByVal percentage As Object, ByVal maxWeight As Object) As String
    Dim threshold As Decimal
    Dim weight As Decimal
    Dim snapshot As CurrentCartShippingSnapshot = Nothing
    If Not TryReadDatabaseDecimal(managedThreshold, threshold) OrElse threshold <= 0D Then
        Return "Tariffa legacy: disponibilità verificata sul valore netto degli articoli idonei e sul peso del carrello."
    End If
    If Not TryGetCurrentShippingSnapshot(snapshot) OrElse
       Not TryReadDatabaseDecimal(maxWeight, weight) Then Return "Disponibilità da verificare."
    If snapshot.TotalWeight > weight Then Return "Questa tariffa non è disponibile per il peso attuale del carrello."
    Dim fixed As Decimal
    Dim percent As Decimal
    Dim isFree As Boolean = TryReadDatabaseDecimal(fixedCost, fixed) AndAlso
                            TryReadDatabaseDecimal(percentage, percent) AndAlso fixed = 0D AndAlso percent = 0D
    Dim benefit As String = If(isFree, "della spedizione gratuita", "di questa tariffa promozionale")
    Dim remaining As Decimal = RoundShippingMoney(RoundShippingMoney(threshold) - snapshot.QualifyingGross)
    If remaining <= 0D Then Return "Hai raggiunto la soglia " & benefit & "."
    Return "Ti mancano " & UiPriceFormatter.FormatStorefrontValue(remaining) &
           " per raggiungere la soglia " & benefit & "."
End Function

Protected Sub gvVettoriPromo_DataBinding(ByVal sender As Object, ByVal e As EventArgs) Handles gvVettoriPromo.DataBinding
    _shippingGoalCandidatesReadThisRequest = True
    _minimumFreeShippingThreshold = Nothing
    If phFreeShippingGoal IsNot Nothing Then phFreeShippingGoal.Visible = False
    If litFreeShippingGoal IsNot Nothing Then litFreeShippingGoal.Text = String.Empty
End Sub

Private Sub TrackFreeShippingGoal(ByVal row As DataRow, ByVal snapshot As CurrentCartShippingSnapshot)
    Dim threshold As Decimal
    Dim fixed As Decimal
    Dim percent As Decimal
    Dim maxWeight As Decimal
    Dim deliveryId As Decimal
    If row Is Nothing OrElse snapshot Is Nothing OrElse
       Not TryReadShippingColumn(row, "id", deliveryId) OrElse deliveryId = 0D OrElse
       Not TryReadShippingColumn(row, "CostoMinimo", threshold) OrElse threshold <= 0D OrElse
       Not TryReadShippingColumn(row, "CostoFisso", fixed) OrElse fixed <> 0D OrElse
       Not TryReadShippingColumn(row, "Costo_Percentuale", percent) OrElse percent <> 0D OrElse
       Not TryReadShippingColumn(row, "PesoMax", maxWeight) OrElse maxWeight < snapshot.TotalWeight Then Return
    threshold = RoundShippingMoney(threshold)
    If threshold <= 0D Then Return
    If Not _minimumFreeShippingThreshold.HasValue OrElse threshold < _minimumFreeShippingThreshold.Value Then
        _minimumFreeShippingThreshold = threshold
    End If
End Sub

Private Sub RefreshFreeShippingGoalCandidates(ByVal snapshot As CurrentCartShippingSnapshot)
    If _shippingGoalCandidatesReadThisRequest Then Return
    _shippingGoalCandidatesReadThisRequest = True
    _minimumFreeShippingThreshold = Nothing
    Try
        ' A normal postback may restore grid rows without RowDataBound. Read the
        ' same filtered datasource, without rebinding or changing radio choices.
        Dim candidates As DataView = TryCast(sdsVettoriPromo.Select(DataSourceSelectArguments.Empty), DataView)
        If candidates Is Nothing Then Return
        For Each candidate As DataRowView In candidates
            TrackFreeShippingGoal(candidate.Row, snapshot)
        Next
    Catch
        _minimumFreeShippingThreshold = Nothing
    End Try
End Sub

Private Sub UpdateFreeShippingGoalNotice()
    If phFreeShippingGoal Is Nothing OrElse litFreeShippingGoal Is Nothing Then Return
    phFreeShippingGoal.Visible = False
    litFreeShippingGoal.Text = String.Empty
    Dim snapshot As CurrentCartShippingSnapshot = Nothing
    If Not TryGetCurrentShippingSnapshot(snapshot) OrElse snapshot.AllItemsFreeShipping Then Return
    RefreshFreeShippingGoalCandidates(snapshot)
    If Not _minimumFreeShippingThreshold.HasValue Then Return
    Dim remaining As Decimal = RoundShippingMoney(_minimumFreeShippingThreshold.Value - snapshot.QualifyingGross)
    If remaining <= 0D Then Return
    litFreeShippingGoal.Text = "Ti mancano <strong>" &
        HttpUtility.HtmlEncode(UiPriceFormatter.FormatStorefrontValue(remaining)) &
        "</strong> per ottenere la spedizione gratuita."
    phFreeShippingGoal.Visible = True
End Sub


Protected Function controllo_img(ByVal temp As Object) As String
    If temp Is Nothing OrElse temp Is DBNull.Value Then
        Return "false"
    End If
    Return "true"
End Function

Protected Function checkImg(ByVal imgname As Object) As String
    Return ThemeManager.ProductThumbnailImageUrl(imgname)
End Function

Private Function CartRecommendationTitle(ByVal row As DataRow) As String
    If row Is Nothing Then Return ""

    Dim title As String = Convert.ToString(row("Descrizione1")).Trim()
    If String.IsNullOrWhiteSpace(title) Then title = Convert.ToString(row("Descrizione2")).Trim()
    If String.IsNullOrWhiteSpace(title) Then title = "Articolo " & SafeInt(row("id"), 0).ToString(CultureInfo.InvariantCulture)
    Return title
End Function

Private Function CartRecommendationMeta(ByVal row As DataRow) As String
    If row Is Nothing Then Return ""

    Dim brand As String = Convert.ToString(row("MarcheDescrizione")).Trim()
    If Not String.IsNullOrWhiteSpace(brand) Then Return brand

    Dim category As String = Convert.ToString(row("CategorieDescrizione")).Trim()
    If Not String.IsNullOrWhiteSpace(category) Then Return category

    Return Convert.ToString(row("Codice")).Trim()
End Function

Private Function CartRecommendationImage(ByVal row As DataRow) As String
    If row Is Nothing Then Return ""
    Return ThemeManager.ProductImageUrl(row("Img1"))
End Function

Private Function CartRecommendationUrl(ByVal row As DataRow) As String
    If row Is Nothing Then Return "articoli.aspx"

    Dim id As Integer = SafeInt(row("id"), 0)
    Dim tcid As Integer = SafeInt(row("TCid"), -1)
    Dim url As String = "articolo.aspx?id=" & id.ToString(CultureInfo.InvariantCulture)
    If tcid > 0 Then url &= "&TCid=" & tcid.ToString(CultureInfo.InvariantCulture)
    Return url
End Function

Private Function CartRecommendationPrice(ByVal row As DataRow) As String
    If row Is Nothing OrElse Not row.Table.Columns.Contains("CartRecommendationDisplayPrice") Then Return ""
    Return Convert.ToString(row("CartRecommendationDisplayPrice"))
End Function

Private Function CartRecommendationKey(ByVal row As DataRow, ByVal mode As String) As String
    If row Is Nothing Then Return ""

    Dim value As String = ""
    Select Case mode
        Case "id"
            Dim id As Integer = SafeInt(row("id"), 0)
            If id > 0 Then value = id.ToString(CultureInfo.InvariantCulture)
        Case "code"
            value = Convert.ToString(row("Codice"))
        Case "url"
            value = CartRecommendationUrl(row)
        Case "nameprice"
            value = CartRecommendationTitle(row) & "|" & CartRecommendationPrice(row)
    End Select

    If String.IsNullOrWhiteSpace(value) Then Return ""
    value = value.Trim().ToUpperInvariant()

    Dim chars As New StringBuilder(value.Length)
    For Each ch As Char In value
        If Char.IsLetterOrDigit(ch) Then chars.Append(ch)
    Next
    Return chars.ToString()
End Function

Private Function CartRecommendationIsDuplicate(ByVal row As DataRow, ByVal seenIds As HashSet(Of String), ByVal seenCodes As HashSet(Of String), ByVal seenUrls As HashSet(Of String), ByVal seenNames As HashSet(Of String)) As Boolean
    Dim idKey As String = CartRecommendationKey(row, "id")
    Dim codeKey As String = CartRecommendationKey(row, "code")
    Dim urlKey As String = CartRecommendationKey(row, "url")
    Dim nameKey As String = CartRecommendationKey(row, "nameprice")

    If idKey <> "" AndAlso seenIds.Contains(idKey) Then Return True
    If codeKey <> "" AndAlso seenCodes.Contains(codeKey) Then Return True
    If urlKey <> "" AndAlso seenUrls.Contains(urlKey) Then Return True
    If nameKey <> "" AndAlso seenNames.Contains(nameKey) Then Return True

    If idKey <> "" Then seenIds.Add(idKey)
    If codeKey <> "" Then seenCodes.Add(codeKey)
    If urlKey <> "" Then seenUrls.Add(urlKey)
    If nameKey <> "" Then seenNames.Add(nameKey)
    Return False
End Function

'

' --- HELPERS (in classe carrello) ---
Private Function RbGetChecked(ByVal ctrl As Control) As Boolean
    Try
        If ctrl Is Nothing Then Return False
        Dim p = ctrl.GetType().GetProperty("Checked")
        If p Is Nothing Then Return False
        Dim v As Object = p.GetValue(ctrl, Nothing)
        If TypeOf v Is Boolean Then Return CBool(v)
        Return False
    Catch
        Return False
    End Try
End Function

Private Sub RbSetChecked(ByVal ctrl As Control, ByVal value As Boolean)
    Try
        If ctrl Is Nothing Then Exit Sub
        Dim p = ctrl.GetType().GetProperty("Checked")
        If p Is Nothing OrElse Not p.CanWrite Then Exit Sub
        p.SetValue(ctrl, value, Nothing)
    Catch
        ' NOP
    End Try
End Sub

Private Function RbGetEnabled(ByVal ctrl As Control) As Boolean
    Try
        If ctrl Is Nothing Then Return False
        Dim p = ctrl.GetType().GetProperty("Enabled")
        If p Is Nothing Then Return False
        Dim v As Object = p.GetValue(ctrl, Nothing)
        If TypeOf v Is Boolean Then Return CBool(v)
        Return False
    Catch
        Return False
    End Try
End Function

Private Sub RbSetEnabled(ByVal ctrl As Control, ByVal value As Boolean)
    Try
        If ctrl Is Nothing Then Exit Sub
        Dim p = ctrl.GetType().GetProperty("Enabled")
        If p Is Nothing OrElse Not p.CanWrite Then Exit Sub
        p.SetValue(ctrl, value, Nothing)
    Catch
        ' NOP
    End Try
End Sub

    'dichiarazioni campi pagina
Private IvaTipo As Integer = 0
Private DispoTipo As Integer = 0
Private DispoMinima As Double = 0

Private qta As Integer = 0
Private TotaleMerce As Double = 0
Protected imponibile As Double = 0
Protected imponibile_gratis As Double = 0
Private calcolo_iva As Double = 0
Private totale As Double = 0
Private pesoTotale As Double = 0

Private indice_riga_da_selezionare As Integer = -1
Private cont_indice_riga As Integer = 0
Private costo_promo_minimo As Double = 0
Private Selezionato_Vettore_Promo As Integer = 0

Private Class CurrentCartShippingSnapshot
    Public HasItems As Boolean
    Public TotalNet As Decimal
    Public TotalGross As Decimal
    Public FreeShippingNet As Decimal
    Public FreeShippingGross As Decimal
    Public QualifyingNet As Decimal
    Public QualifyingGross As Decimal
    Public TotalWeight As Decimal
    Public AllItemsFreeShipping As Boolean
End Class

Private _shippingRebuildAttemptedThisRequest As Boolean
' Assicurazione del vettore letto in questa richiesta: offerta solo se la lettura e riuscita e la percentuale non e zero.
Private _insuranceKnown As Boolean
Private _insuranceAvailable As Boolean
Private _shippingEligibilityRebuiltThisRequest As Boolean
Private _shippingSelectionValidatedThisRequest As Boolean
Private _validatedDeliveryIdThisRequest As Integer
Private _currentShippingSnapshot As CurrentCartShippingSnapshot
Private _shippingSnapshotReadAttemptedThisRequest As Boolean
Private _minimumFreeShippingThreshold As Nullable(Of Decimal)
Private _shippingGoalCandidatesReadThisRequest As Boolean
Private _specialFreeShippingAppliedThisRequest As Boolean

Private Cookie As String = ""
Private RitiroSede As Boolean = False

' Spese del vettore scelto (assicurazione e contrassegno), lette dal database come NUMERI: mai dal testo di etichette o
' caselle, dove un valore con tre decimali verrebbe scambiato per migliaia. Valgono per la sola richiesta in corso.
Private Structure CarrierCharges
    Public InsurancePercent As Decimal
    Public InsuranceMinimum As Decimal
    Public CodPercent As Decimal
    Public CodFixed As Decimal
    Public CodMinimum As Decimal
End Structure
Private _carrierCodKnown As Boolean
Private _carrierCodPercent As Decimal
Private _carrierCodFixed As Decimal
Private _carrierCodMinimum As Decimal
Private _carrierChargesInvalid As Boolean

' NULL nel database = zero. Chiave assente, tipo non numerico, valore fuori scala o negativo = lettura fallita (mai zero in silenzio).
Private Function TryReadCarrierCharge(ByVal raw As Object, ByRef value As Decimal) As Boolean
    value = 0D
    If raw Is Nothing Then Return False
    If raw Is DBNull.Value Then Return True
    Dim parsed As Decimal
    If Not TryReadDatabaseDecimal(raw, parsed) OrElse parsed < 0D Then Return False
    value = parsed
    Return True
End Function

Private Function TryReadCarrierKey(ByVal values As System.Collections.Specialized.IOrderedDictionary,
                                   ByVal name As String, ByRef value As Decimal) As Boolean
    value = 0D
    If values Is Nothing OrElse Not values.Contains(name) Then Return False
    Return TryReadCarrierCharge(values(name), value)
End Function

Private Function TryReadGridCarrierCharges(ByVal grid As GridView, ByVal rowIndex As Integer,
                                           ByRef charges As CarrierCharges) As Boolean
    charges = New CarrierCharges()
    If grid Is Nothing OrElse rowIndex < 0 OrElse rowIndex >= grid.DataKeys.Count Then Return False
    Dim values As System.Collections.Specialized.IOrderedDictionary = grid.DataKeys(rowIndex).Values
    Return TryReadCarrierKey(values, "AssicurazionePercentuale", charges.InsurancePercent) AndAlso
           TryReadCarrierKey(values, "AssicurazioneMinimo", charges.InsuranceMinimum) AndAlso
           TryReadCarrierKey(values, "ContrassegnoPercentuale", charges.CodPercent) AndAlso
           TryReadCarrierKey(values, "ContrassegnoFisso", charges.CodFixed) AndAlso
           TryReadCarrierKey(values, "ContrassegnoMinimo", charges.CodMinimum)
End Function

' Unico punto che applica le spese del vettore scelto. Restituisce True se l'assicurazione e disponibile.
' Lettura fallita: nessun importo, contrassegno non noto e consegna non convalidabile (_carrierChargesInvalid).
Private Function ApplyCarrierCharges(ByVal readOk As Boolean, ByVal charges As CarrierCharges) As Boolean
    If Not readOk Then
        charges = New CarrierCharges()
        _carrierChargesInvalid = True
    End If
    _carrierCodKnown = readOk
    _carrierCodPercent = charges.CodPercent
    _carrierCodFixed = charges.CodFixed
    _carrierCodMinimum = charges.CodMinimum
    RitiroSede = (charges.CodPercent = 0D)

    Dim minimum As Double = CDbl(charges.InsuranceMinimum)
    Dim insurance As Double = (CDbl(charges.InsurancePercent) * SafeMoney(lblImponibile.Text, 0)) / 100
    If insurance < minimum Then insurance = minimum
    ' Un vettore che non offre l'assicurazione non ha un importo, nemmeno con un minimo impostato:
    ' cosi nessuna casella mandata spuntata dal browser puo creare un addebito.
    _insuranceKnown = True
    _insuranceAvailable = readOk AndAlso charges.InsurancePercent <> 0D
    If Not _insuranceAvailable Then insurance = 0
    lblAssicurazione.Text = FormatCurrencyIt(insurance)

    ' Le caselle nascoste non portano piu valori: nessun calcolo le legge e quello che torna dal browser non conta.
    tbContrFisso.Text = ""
    tbContrPerc.Text = ""
    tbContrMinimo.Text = ""
    Return _insuranceAvailable
End Function

'Enum Lst
Private Enum Lst
    indirizzoSpedizione = 1
    destinazioneAlternativa = 2
End Enum

'ExecuteInsert
    'ExecuteInsert (INSERT vero)
Protected Function ExecuteInsert(ByVal table As String, ByVal fields As String, ByVal valuesPart As String, Optional ByVal params As Dictionary(Of String, String) = Nothing) As Object
    Dim sqlString As String = "INSERT INTO " & table & " (" & fields & ") VALUES (" & valuesPart & ")"
    ExecuteNonQuery(False, sqlString, params)
    Return Nothing
    End Function

    'ExecuteInsert_Legacy (NON Ã¨ un overload: serve solo se nel progetto esistono vecchie chiamate â€œstraneâ€)
    'ATTENZIONE: non fa niente. Se qualche punto del codice la usa davvero, va corretto quel punto.
Protected Function ExecuteInsert_Legacy(ByVal table As String, ByVal fieldAndValues As String, Optional ByVal wherePart As String = "", Optional ByVal params As Dictionary(Of String, String) = Nothing) As Object
    Return Nothing
    End Function


' serve perchÃ© nel tuo Catch fai LogEx(..., sqlString) fuori scope
Private lastSqlString As String = ""

    ' Evita doppi aggiornamenti nella stessa request (es. click evento + altra chiamata indiretta)
    Private _carrelloAggiornatoThisRequest As Boolean = False
    Private _cartPriceRevalidationBlockedThisRequest As Boolean = False

    Private Structure CartRowInfo
    Public Id As Integer
    Public ArtId As Integer
    Public TCId As Integer
    Public Qnt As Decimal
    End Structure

' =========================
' PATCH STEP 4 - HELPERS
' =========================

Private Const SessUtentiId_A As String = "UTENTIID"
Private Const SessUtentiId_B As String = "UtentiId"
Private Const SessUtentiId_C As String = "UtentiID"

Private Const SessListino_A As String = "Listino"
Private Const SessListino_B As String = "listino"

Private Const SessLoginId_A As String = "LoginId"
Private Const SessLoginId_B As String = "LOGINID"
Private Const SessCartShippingAddress As String = "SCEGLIINDIRIZZO"
Private Const SessCartShippingAddressManual As String = "CART_SELECTED_ADDRESS_IS_MANUAL"
Private Const SessCartAddressEditorOpen As String = "CART_ADDRESS_EDITOR_OPEN"
Private Const SessCartAddressEditorMode As String = "CART_ADDRESS_EDITOR_MODE"
Private Const SessCartAddressEditorId As String = "CART_ADDRESS_EDITOR_ID"
Private Const InvalidShippingAddressMessage As String = "L'indirizzo di spedizione selezionato non è più valido. Seleziona nuovamente l'indirizzo e conferma l'ordine."

    Private Function GetSessionInt(ByVal key As String, Optional ByVal def As Integer = 0) As Integer
    Try
        Dim o As Object = Session(key)
        If o Is Nothing OrElse o Is DBNull.Value Then Return def

        Dim n As Integer
        If Integer.TryParse(o.ToString(), n) Then Return n

        Return def
    Catch
        Return def
    End Try
    End Function

    Private Function GuardCartSessionForSensitiveAction() As Boolean
        ' L'accesso al carrello e alle sue righe non richiede autenticazione.
        ' Il login resta obbligatorio soltanto nel passaggio checkout/ordine.
        Return True
    End Function

    Private Function IsLoginRequiredAnonymousFastPath(ByVal loginId As Integer) As Boolean
        Return loginId <= 0 AndAlso IsLoginRequiredCartRequest()
    End Function

    Private Function IsLoginRequiredCartRequest() As Boolean
        Return String.Equals(Request.QueryString("loginrequired"), "1", StringComparison.OrdinalIgnoreCase)
    End Function

    Private Sub ApplyLoginRequiredAnonymousFastPath()
        If pnlLoginRequired IsNot Nothing Then pnlLoginRequired.Visible = True
        If tOrdine IsNot Nothing Then tOrdine.Visible = False
        If pnlCheckoutConfirm IsNot Nothing Then pnlCheckoutConfirm.Visible = False

        If pnlFatturazione IsNot Nothing Then pnlFatturazione.Visible = False
        If PnlSpedizione IsNot Nothing Then PnlSpedizione.Visible = False
        If PnlDestinazione IsNot Nothing Then PnlDestinazione.Visible = False
        If Panel_Note IsNot Nothing Then Panel_Note.Visible = False
        If pSpedizione IsNot Nothing Then pSpedizione.Visible = False
        If pAssicurazione IsNot Nothing Then pAssicurazione.Visible = False
        If pPagamento IsNot Nothing Then pPagamento.Visible = False
    End Sub

    Private Function GetUtentiIdSafe(Optional ByVal defaultVal As Integer = 0) As Integer
    Dim id As Integer = GetSessionInt(SessUtentiId_A, 0)
    If id = 0 Then id = GetSessionInt(SessUtentiId_B, 0)
    If id = 0 Then id = GetSessionInt(SessUtentiId_C, 0)

    If id > 0 Then
        Session(SessUtentiId_A) = id
    End If

    Return If(id > 0, id, defaultVal)
    End Function

    Private Function GetCartShippingAddressIsManual() As Boolean
        Return GetSessionInt(SessCartShippingAddressManual, 0) = 1
    End Function

    Private Sub SetCartShippingAddressIsManual(ByVal isManual As Boolean)
        Session(SessCartShippingAddressManual) = If(isManual, 1, 0)
    End Sub

    Private Function GetCartShippingAddressId() As Integer
        Return GetSessionInt(SessCartShippingAddress, 0)
    End Function

    Private Sub SetCartShippingAddressId(ByVal addressId As Integer)
        If addressId > 0 Then
            Session(SessCartShippingAddress) = addressId
        Else
            Session(SessCartShippingAddress) = Nothing
        End If
    End Sub

    Private Function DbText(ByVal value As Object) As String
        If value Is Nothing OrElse value Is DBNull.Value Then Return ""
        Return value.ToString()
    End Function

    Private Sub SetAddressSelectionMessage(ByVal message As String, Optional ByVal isError As Boolean = False)
        If lblAddressSelectionMessage IsNot Nothing Then
            lblAddressSelectionMessage.Text = message
            lblAddressSelectionMessage.CssClass = If(isError, "ks-alert ks-alert-danger d-block mt-2", "body-text-3 text-main-2 d-block mt-2")
            If isError Then
                lblAddressSelectionMessage.Attributes("role") = "alert"
            Else
                lblAddressSelectionMessage.Attributes.Remove("role")
            End If
        End If
    End Sub

    Private Sub ShowCartPriceRevalidationMessage()
        If pnlCartPriceRevalidation Is Nothing OrElse litCartPriceRevalidation Is Nothing Then Return

        Dim msg As String = ""
        If Session(CartPriceRevalidationHelper.SessionMessageKey) IsNot Nothing Then
            msg = Convert.ToString(Session(CartPriceRevalidationHelper.SessionMessageKey))
        End If

        _paymentGuideMessage = msg
        pnlCartPriceRevalidation.Visible = Not String.IsNullOrWhiteSpace(msg)
        litCartPriceRevalidation.Text = msg
        Session(CartPriceRevalidationHelper.SessionMessageKey) = Nothing
        Session(CartPriceRevalidationHelper.SessionChangedKey) = Nothing
    End Sub

    ' PAYPAL-FAILED-PAYMENT-GUIDE-1A: messaggio del pay-first letto in ShowCartPriceRevalidationMessage; la guida si decide a carrello ormai legato (PreRenderComplete).
    Private _paymentGuideMessage As String = ""

    Private Sub ApplyPaymentGuide()
        If pnlPaymentGuide Is Nothing OrElse phGuideRetry Is Nothing OrElse phGuideWait Is Nothing OrElse phGuideContact Is Nothing Then Return
        pnlPaymentGuide.Visible = False
        Dim kind As PaymentGuideKind = KeepStorePaymentGuide.Resolve(_paymentGuideMessage)
        If kind = PaymentGuideKind.None OrElse GetSessionInt("LoginId", 0) <= 0 OrElse Not _cartHasItems Then Return
        If Me.Repeater1.Items.Count = 0 AndAlso Me.gvArticoliGratis.Items.Count = 0 Then Return
        Dim encoded As String = HttpUtility.HtmlEncode(_paymentGuideMessage.Trim())
        litPaymentGuideMessageRetry.Text = encoded
        litPaymentGuideMessageWait.Text = encoded
        litPaymentGuideMessageContact.Text = encoded
        phGuideRetry.Visible = (kind = PaymentGuideKind.Retry)
        phGuideWait.Visible = (kind = PaymentGuideKind.Wait)
        phGuideContact.Visible = (kind = PaymentGuideKind.Contact)
        pnlPaymentGuide.Visible = True
        pnlCartPriceRevalidation.Visible = False
    End Sub

    Private Sub ShowCartRecoveryMessage()
        If lnkCartRecoveryOrders IsNot Nothing Then lnkCartRecoveryOrders.Visible = False
        If Session Is Nothing Then Return

        Dim code As String = Convert.ToString(Session(CartRecoveryCodeKey))
        Dim createdRaw As String = Convert.ToString(Session(CartRecoveryCreatedUtcKey))
        Session.Remove(CartRecoveryCodeKey)
        Session.Remove(CartRecoveryCreatedUtcKey)

        Dim createdUtc As DateTime
        If Not DateTime.TryParseExact(createdRaw, "o", CultureInfo.InvariantCulture,
                                      DateTimeStyles.RoundtripKind, createdUtc) Then Return
        Dim age As TimeSpan = DateTime.UtcNow.Subtract(createdUtc.ToUniversalTime())
        If age < TimeSpan.Zero OrElse age > TimeSpan.FromMinutes(5) Then Return

        Dim severity As String = ""
        Dim title As String = ""
        Dim message As String = ""
        Select Case code
            Case "order_already_registered"
                severity = "warning" : title = "Ordine già registrato" : message = "Questa richiesta d'ordine risulta già registrata: non inviarla di nuovo. Prima di un nuovo ordine controlla I miei ordini."
            Case "cart_updated"
                severity = "info" : title = "Carrello aggiornato" : message = "Le modifiche sono state salvate."
            Case "remove_ok"
                severity = "info" : title = "Articolo rimosso" : message = "Il carrello è stato aggiornato."
            Case "clear_ok"
                severity = "info" : title = "Carrello svuotato" : message = "Non ci sono più articoli nel carrello."
            Case "clear_already_empty"
                severity = "info" : title = "Il carrello è già vuoto" : message = "Non è stata necessaria alcuna modifica."
            Case "cart_already_updated"
                severity = "info" : title = "Carrello già aggiornato" : message = "Lo stato corrente è già quello richiesto."
            Case "mutation_failed"
                severity = "error" : title = "Non è stato possibile aggiornare il carrello" : message = "Controlla il carrello e riprova."
            Case "mutation_indeterminate"
                severity = "warning" : title = "Controlla lo stato del carrello" : message = "Non possiamo confermare l'esito della richiesta precedente. Verifica il carrello attuale prima di riprovare."
            Case "mutation_processing"
                severity = "warning" : title = "Aggiornamento in corso" : message = "Attendi qualche secondo, controlla il carrello e riprova se necessario."
            Case Else
                Return
        End Select

        If pnlCartRecovery Is Nothing OrElse litCartRecoveryTitle Is Nothing OrElse litCartRecoveryMessage Is Nothing Then Return
        litCartRecoveryTitle.Text = HttpUtility.HtmlEncode(title)
        litCartRecoveryMessage.Text = HttpUtility.HtmlEncode(message)
        pnlCartRecovery.CssClass = "ks-alert ks-cart-recovery ks-cart-recovery--" & severity
        pnlCartRecovery.Attributes.Remove("hidden")
        pnlCartRecovery.Attributes("role") = If(severity = "error", "alert", "status")
        pnlCartRecovery.Attributes("aria-live") = If(severity = "error", "assertive", "polite")
        If String.Equals(code, "order_already_registered", StringComparison.Ordinal) AndAlso lnkCartRecoveryOrders IsNot Nothing Then
            lnkCartRecoveryOrders.NavigateUrl = ResolveUrl("~/documenti.aspx?t=4")
            lnkCartRecoveryOrders.Visible = True
        End If
        If severity = "error" Then
            ScriptManager.RegisterStartupScript(Me, Me.GetType(), "focusCartRecovery",
                "setTimeout(function(){var e=document.getElementById('pnlCartRecovery');if(e){e.focus();}},0);", True)
        End If
    End Sub

    Private Sub ShowOrderInventoryAvailabilityMessage()
        If pnlOrderInventoryAvailability Is Nothing OrElse litOrderInventoryAvailability Is Nothing Then Return

        Dim message As String = ""
        Dim stockErrorRequested As Boolean = String.Equals(Request.QueryString("stockerror"), "1", StringComparison.OrdinalIgnoreCase)
        If stockErrorRequested Then
            Dim refreshedLineKeys As String = ""
            Dim technicalFailure As Boolean = False
            If TryReevaluateCurrentOrderInventoryFailure(message, refreshedLineKeys, technicalFailure) Then
                Session(OrderInventoryAvailabilityService.SessionLineKeysKey) = refreshedLineKeys
            Else
                Session(OrderInventoryAvailabilityService.SessionLineKeysKey) = Nothing
                If technicalFailure Then message = OrderInventoryAvailabilityService.TechnicalErrorMessage
            End If
        ElseIf Session(OrderInventoryAvailabilityService.SessionMessageKey) IsNot Nothing Then
            message = Convert.ToString(Session(OrderInventoryAvailabilityService.SessionMessageKey))
        End If

        Dim safeHtml As String = BuildSafeInventoryAvailabilityHtml(message)
        pnlOrderInventoryAvailability.Visible = Not String.IsNullOrWhiteSpace(safeHtml)
        litOrderInventoryAvailability.Text = safeHtml
        Session(OrderInventoryAvailabilityService.SessionMessageKey) = Nothing

        If pnlOrderInventoryAvailability.Visible Then
            ScriptManager.RegisterStartupScript(Me, Me.GetType(), "focusOrderInventoryAvailability", "setTimeout(function(){var e=document.getElementById('pnlOrderInventoryAvailability');if(e){e.focus();}},0);", True)
        End If
    End Sub

    Private Function TryReevaluateCurrentOrderInventoryFailure(ByRef message As String,
                                                               ByRef lineKeys As String,
                                                               ByRef technicalFailure As Boolean) As Boolean
        message = ""
        lineKeys = ""
        technicalFailure = False

        Dim loginId As Integer = GetLoginIdSafe(0)
        If loginId <= 0 Then Return False

        Try
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                Dim transaction As MySqlTransaction = conn.BeginTransaction(IsolationLevel.ReadCommitted)
                Try
                    OrderInventoryAvailabilityService.InspectCurrentCart(conn, transaction, loginId)
                    transaction.Rollback()
                    Return False
                Catch ex As OrderInventoryAvailabilityException
                    Try
                        transaction.Rollback()
                    Catch
                    End Try
                    message = ex.BuildUserMessage()
                    lineKeys = ex.BuildLineKeys()
                    Return True
                Catch
                    Try
                        transaction.Rollback()
                    Catch
                    End Try
                    technicalFailure = True
                    Return False
                Finally
                    transaction.Dispose()
                End Try
            End Using
        Catch
            technicalFailure = True
            Return False
        End Try
    End Function

    Private Function TryDispatchCurrentCheckoutStockFailure() As Boolean
        Dim message As String = ""
        Dim lineKeys As String = ""
        Dim technicalFailure As Boolean = False
        If Not TryReevaluateCurrentOrderInventoryFailure(message, lineKeys, technicalFailure) Then
            Return False
        End If

        Session(OrderInventoryAvailabilityService.SessionMessageKey) = message
        Session(OrderInventoryAvailabilityService.SessionLineKeysKey) = lineKeys
        CheckoutTerminalOutcomeDispatcher.Dispatch(HttpContext.Current, CheckoutTerminalOutcome.StockFailure)
        Return True
    End Function

    Private Sub ApplyCartNoStoreHeaders()
        If Response Is Nothing Then Return
        Response.Cache.SetCacheability(HttpCacheability.NoCache)
        Response.Cache.SetNoStore()
        Response.Cache.SetRevalidation(HttpCacheRevalidation.AllCaches)
        Response.Cache.SetMaxAge(TimeSpan.Zero)
        Response.Cache.SetExpires(DateTime.UtcNow.AddYears(-1))
        Response.Cache.SetValidUntilExpires(False)
    End Sub

    Private Function BuildSafeInventoryAvailabilityHtml(ByVal rawMessage As String) As String
        If String.IsNullOrWhiteSpace(rawMessage) Then Return ""

        Dim parsed As New List(Of InventoryAvailabilityDisplayLine)()
        Dim normalized As String = rawMessage.Replace(vbCrLf, vbLf).Replace(vbCr, vbLf)
        Dim linePattern As New Regex("^\s*Codice\s+([A-Za-z0-9][A-Za-z0-9._/+ -]{0,63})\s*:\s*Quantità richiesta:\s*([0-9]+(?:[.,][0-9]+)?)\s*;\s*Disponibilità attuale:\s*([0-9]+(?:[.,][0-9]+)?)\s*$", RegexOptions.IgnoreCase)
        For Each candidate As String In normalized.Split(vbLf)
            Dim match As Match = linePattern.Match(If(candidate, ""))
            If Not match.Success Then Continue For

            Dim line As New InventoryAvailabilityDisplayLine()
            line.CommercialCode = match.Groups(1).Value.Trim()
            line.Requested = match.Groups(2).Value.Replace(",", ".")
            line.Available = match.Groups(3).Value.Replace(",", ".")
            parsed.Add(line)
        Next

        If parsed.Count = 0 Then
            Return "<p class=""ks-order-inventory-alert__lead"">Uno o più articoli non sono disponibili nella quantità richiesta.</p>" &
                "<p class=""ks-order-inventory-alert__action""><strong>Cosa fare:</strong> modifica la quantità oppure rimuovi l'articolo, premi <strong>Aggiorna carrello</strong> e conferma nuovamente l'ordine.</p>"
        End If

        Dim result As New StringBuilder()
        result.Append("<p class=""ks-order-inventory-alert__lead"">Controlla gli articoli indicati prima di confermare nuovamente l'ordine.</p>")
        result.Append("<ul class=""ks-order-inventory-alert__items"">")
        For Each line As InventoryAvailabilityDisplayLine In parsed
            result.Append("<li class=""ks-order-inventory-alert__item"">")
            result.Append("<span class=""ks-order-inventory-alert__code-label"">Codice articolo</span>")
            result.Append("<strong class=""ks-order-inventory-alert__code"">")
            result.Append(HttpUtility.HtmlEncode(line.CommercialCode))
            result.Append("</strong>")
            result.Append("<span class=""ks-order-inventory-alert__quantity""><span>Richiesta</span><strong>")
            result.Append(HttpUtility.HtmlEncode(line.Requested))
            result.Append("</strong></span>")
            result.Append("<span class=""ks-order-inventory-alert__quantity ks-order-inventory-alert__quantity--available""><span>Disponibile</span><strong>")
            result.Append(HttpUtility.HtmlEncode(line.Available))
            result.Append("</strong></span>")
            result.Append("</li>")
        Next
        result.Append("</ul>")
        result.Append("<p class=""ks-order-inventory-alert__action""><strong>Cosa fare:</strong> modifica la quantità oppure rimuovi l'articolo, premi <strong>Aggiorna carrello</strong> e conferma nuovamente l'ordine.</p>")
        Return result.ToString()
    End Function

    Private Function GetOrderNotesText() As String
        If txtNoteSpedizione Is Nothing OrElse txtNoteSpedizione.Text Is Nothing Then Return ""
        Return txtNoteSpedizione.Text
    End Function

    Private Function ValidateOrderNotesLength() As Boolean
        Dim note As String = GetOrderNotesText()
        If note.Length <= OrderNotesMaxLength Then Return True

        SetAddressSelectionMessage(OrderNotesLimitMessage)
        SetCheckoutStep("checkout")
        If tOrdine IsNot Nothing Then tOrdine.Visible = True
        ApplyCheckoutStepUi()
        Return False
    End Function

    Private Function TermsConsentAccepted() As Boolean
        Return chkTermsConsent IsNot Nothing AndAlso chkTermsConsent.Checked
    End Function

    Private Sub SetTermsConsentError(ByVal message As String)
        If lblTermsConsentError Is Nothing Then Return

        lblTermsConsentError.Text = If(message, "")
        lblTermsConsentError.Visible = Not String.IsNullOrWhiteSpace(lblTermsConsentError.Text)
    End Sub

    Private Sub SetShippingAddressUxState(ByVal badgeText As String, ByVal hintText As String)
        If lblAddressSelectionBadge IsNot Nothing Then lblAddressSelectionBadge.Text = badgeText
        If lblAddressSelectionHint IsNot Nothing Then lblAddressSelectionHint.Text = hintText
        If lblAddressSelectionInlineStatus IsNot Nothing Then lblAddressSelectionInlineStatus.Text = badgeText & " - " & hintText
        UpdateShippingAddressQualityHint()
    End Sub

    Private Function CleanCartAddressInput(ByVal value As String) As String
        If value Is Nothing Then Return ""
        Return value.Trim()
    End Function

    Private Function NormalizeCartCap(ByVal value As String) As String
        Dim cap As String = CleanCartAddressInput(value)
        If cap.Length > 5 Then cap = cap.Substring(0, 5)
        Return cap
    End Function

    Private Function GetCartCityOptionKey(ByVal city As String, ByVal province As String) As String
        Return CleanCartAddressInput(city) & "|" & CleanCartAddressInput(province)
    End Function

    Private Function LoadCityRegistryOptionsByCap(ByVal cap As String) As List(Of CityRegistryAddressOption)
        Dim options As New List(Of CityRegistryAddressOption)
        cap = NormalizeCartCap(cap)
        If cap = "" Then Return options

        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()
            Using cmd As New MySqlCommand(
                "SELECT DISTINCT pc.code AS Cap, pc.name_city AS Citta, c.abbreviation_province AS Provincia " &
                "FROM city_registry.postcode_codes pc " &
                "LEFT JOIN city_registry.cities c ON c.name = pc.name_city " &
                "LEFT JOIN city_registry.provinces pr ON pr.abbreviation = c.abbreviation_province " &
                "WHERE pc.code = @Cap " &
                "ORDER BY pc.name_city, c.abbreviation_province", conn)
                cmd.Parameters.AddWithValue("@Cap", cap)
                Using dr As MySqlDataReader = cmd.ExecuteReader()
                    While dr.Read()
                        Dim citta As String = If(IsDBNull(dr("Citta")), "", dr("Citta").ToString().Trim())
                        Dim provincia As String = If(IsDBNull(dr("Provincia")), "", dr("Provincia").ToString().Trim())
                        If citta <> "" Then
                            options.Add(New CityRegistryAddressOption With {
                                .Cap = cap,
                                .Citta = citta,
                                .Provincia = provincia
                            })
                        End If
                    End While
                End Using
            End Using
        End Using

        Return options
    End Function

    Private Sub ClearCartCityResolution()
        If ddlCartCittaA IsNot Nothing Then
            ddlCartCittaA.Items.Clear()
            ddlCartCittaA.Visible = False
        End If
        If hfCartResolvedCap IsNot Nothing Then hfCartResolvedCap.Value = ""
        If hfCartResolvedCity IsNot Nothing Then hfCartResolvedCity.Value = ""
        If hfCartResolvedProvince IsNot Nothing Then hfCartResolvedProvince.Value = ""
        If tbCartCittaA IsNot Nothing Then tbCartCittaA.Text = ""
        If tbCartProvinciaA IsNot Nothing Then tbCartProvinciaA.Text = ""
    End Sub

    Private Sub SetCartCityResolution(ByVal cap As String, ByVal city As String, ByVal province As String)
        cap = NormalizeCartCap(cap)
        city = CleanCartAddressInput(city)
        province = CleanCartAddressInput(province)
        If hfCartResolvedCap IsNot Nothing Then hfCartResolvedCap.Value = cap
        If hfCartResolvedCity IsNot Nothing Then hfCartResolvedCity.Value = city
        If hfCartResolvedProvince IsNot Nothing Then hfCartResolvedProvince.Value = province
        If tbCartCittaA IsNot Nothing Then tbCartCittaA.Text = city
        If tbCartProvinciaA IsNot Nothing Then tbCartProvinciaA.Text = province
        If tbCartNazioneA IsNot Nothing AndAlso CleanCartAddressInput(tbCartNazioneA.Text) = "" Then tbCartNazioneA.Text = "IT"
    End Sub

    Private Sub BindCartCityOptions(ByVal options As List(Of CityRegistryAddressOption), Optional ByVal selectedKey As String = "")
        If ddlCartCittaA Is Nothing Then Return

        ddlCartCittaA.Items.Clear()
        ddlCartCittaA.Items.Add(New ListItem("Seleziona citta", ""))
        For Each item As CityRegistryAddressOption In options
            Dim text As String = item.Citta
            If item.Provincia <> "" Then text &= " (" & item.Provincia & ")"
            ddlCartCittaA.Items.Add(New ListItem(text, GetCartCityOptionKey(item.Citta, item.Provincia)))
        Next
        ddlCartCittaA.Visible = True

        If selectedKey <> "" AndAlso ddlCartCittaA.Items.FindByValue(selectedKey) IsNot Nothing Then
            ddlCartCittaA.SelectedValue = selectedKey
        End If
    End Sub

    Private Sub ResolveCartAddressCap(Optional ByVal selectedKey As String = "")
        Dim cap As String = NormalizeCartCap(If(tbCartCapA IsNot Nothing, tbCartCapA.Text, ""))

        ClearCartCityResolution()
        If tbCartCapA IsNot Nothing Then tbCartCapA.Text = cap

        If cap = "" Then
            SetCartAddressEditorMessage("Inserisci il CAP per rilevare citta e provincia.", True)
            Return
        End If

        Try
            Dim options As List(Of CityRegistryAddressOption) = LoadCityRegistryOptionsByCap(cap)
            If options.Count = 0 Then
                SetCartAddressEditorMessage("CAP non riconosciuto. Verifica il CAP prima di salvare l'indirizzo.", True)
                Return
            End If

            If options.Count = 1 Then
                Dim one As CityRegistryAddressOption = options(0)
                SetCartCityResolution(cap, one.Citta, one.Provincia)
                SetCartAddressEditorMessage("Citta e provincia rilevate dal CAP.", False)
                Return
            End If

            BindCartCityOptions(options, selectedKey)
            If selectedKey <> "" Then
                Dim parts() As String = selectedKey.Split("|"c)
                If parts.Length >= 2 Then
                    SetCartCityResolution(cap, parts(0), parts(1))
                    SetCartAddressEditorMessage("Citta e provincia rilevate dal CAP.", False)
                    Return
                End If
            End If

            SetCartAddressEditorMessage("Sono disponibili piu citta per questo CAP. Seleziona quella corretta.", True)
        Catch ex As Exception
            LogEx(ex, "ResolveCartAddressCap")
            SetCartAddressEditorMessage("Non e stato possibile verificare il CAP. Riprova tra qualche minuto.", True)
        End Try
    End Sub

    Private Function GetCartAddressEditorOpen() As Boolean
        Return String.Equals(Convert.ToString(Session(SessCartAddressEditorOpen)), "1", StringComparison.Ordinal)
    End Function

    Private Function IsAddressEditModeActive() As Boolean
        Return GetCartAddressEditorOpen()
    End Function

    Private Sub SetCartAddressEditorState(ByVal isOpen As Boolean, ByVal mode As String, ByVal addressId As Integer)
        Session(SessCartAddressEditorOpen) = If(isOpen, "1", "0")
        Session(SessCartAddressEditorMode) = If(String.Equals(mode, "edit", StringComparison.OrdinalIgnoreCase), "edit", "add")
        Session(SessCartAddressEditorId) = Math.Max(0, addressId).ToString(CultureInfo.InvariantCulture)
    End Sub

    Private Function GetCartAddressEditorMode() As String
        Dim mode As String = Convert.ToString(Session(SessCartAddressEditorMode))
        If String.Equals(mode, "edit", StringComparison.OrdinalIgnoreCase) Then Return "edit"
        Return "add"
    End Function

    Private Function GetCartAddressEditorId() As Integer
        Dim id As Integer = 0
        Integer.TryParse(Convert.ToString(Session(SessCartAddressEditorId)), id)
        Return Math.Max(0, id)
    End Function

    Private Sub SetCartAddressEditorMessage(ByVal message As String, Optional ByVal isError As Boolean = False)
        If lblCartAddressEditorMessage Is Nothing Then Return
        lblCartAddressEditorMessage.Text = message
        If String.IsNullOrWhiteSpace(message) Then
            lblCartAddressEditorMessage.CssClass = "ks-address-form-message"
        Else
            lblCartAddressEditorMessage.CssClass = If(isError, "ks-address-form-message is-error", "ks-address-form-message is-ok")
        End If
    End Sub

    Private Sub ClearCartAddressEditorFields()
        If hfCartAddressMode IsNot Nothing Then hfCartAddressMode.Value = "add"
        If hfCartAddressId IsNot Nothing Then hfCartAddressId.Value = "0"
        If tbCartRagioneSocialeA IsNot Nothing Then tbCartRagioneSocialeA.Text = ""
        If tbCartNomeA IsNot Nothing Then tbCartNomeA.Text = ""
        If tbCartIndirizzoA IsNot Nothing Then tbCartIndirizzoA.Text = ""
        If tbCartCapA IsNot Nothing Then tbCartCapA.Text = ""
        If tbCartCittaA IsNot Nothing Then tbCartCittaA.Text = ""
        If tbCartProvinciaA IsNot Nothing Then tbCartProvinciaA.Text = ""
        If ddlCartCittaA IsNot Nothing Then
            ddlCartCittaA.Items.Clear()
            ddlCartCittaA.Visible = False
        End If
        If hfCartResolvedCap IsNot Nothing Then hfCartResolvedCap.Value = ""
        If hfCartResolvedCity IsNot Nothing Then hfCartResolvedCity.Value = ""
        If hfCartResolvedProvince IsNot Nothing Then hfCartResolvedProvince.Value = ""
        If tbCartZona IsNot Nothing Then tbCartZona.Text = ""
        If tbCartTelefonoA IsNot Nothing Then tbCartTelefonoA.Text = ""
        If tbCartCellulareA IsNot Nothing Then tbCartCellulareA.Text = ""
        If tbCartFaxA IsNot Nothing Then tbCartFaxA.Text = ""
        If tbCartNote IsNot Nothing Then tbCartNote.Text = ""
        If tbCartNazioneA IsNot Nothing Then tbCartNazioneA.Text = "IT"
        If chkCartAddressUseForOrder IsNot Nothing Then chkCartAddressUseForOrder.Checked = True
        If chkCartAddressSetDefault IsNot Nothing Then chkCartAddressSetDefault.Checked = False
        SetCartAddressEditorMessage("")
    End Sub

    Private Function ValidateCartAddressEditor() As List(Of String)
        Dim errors As New List(Of String)

        If String.IsNullOrWhiteSpace(tbCartIndirizzoA.Text) Then errors.Add("Inserire l'indirizzo.")
        Dim cap As String = NormalizeCartCap(tbCartCapA.Text)
        If cap = "" OrElse cap.Length <> 5 Then errors.Add("Inserire un CAP valido di 5 caratteri.")
        If String.IsNullOrWhiteSpace(tbCartCittaA.Text) Then errors.Add("Selezionare una citta valida per il CAP.")
        If String.IsNullOrWhiteSpace(tbCartProvinciaA.Text) Then errors.Add("La provincia deve essere rilevata dal CAP.")
        If CleanCartAddressInput(tbCartRagioneSocialeA.Text).Length > 100 Then errors.Add("La ragione sociale/cognome e troppo lunga.")
        If CleanCartAddressInput(tbCartNomeA.Text).Length > 50 Then errors.Add("Il nome e troppo lungo.")
        If CleanCartAddressInput(tbCartIndirizzoA.Text).Length > 100 Then errors.Add("L'indirizzo e troppo lungo.")
        If CleanCartAddressInput(tbCartCapA.Text).Length > 10 Then errors.Add("Il CAP e troppo lungo.")
        If CleanCartAddressInput(tbCartCittaA.Text).Length > 80 Then errors.Add("La citta e troppo lunga.")
        If CleanCartAddressInput(tbCartProvinciaA.Text).Length > 10 Then errors.Add("La provincia e troppo lunga.")
        If CleanCartAddressInput(tbCartZona.Text).Length > 100 Then errors.Add("La zona e troppo lunga.")
        If CleanCartAddressInput(tbCartTelefonoA.Text).Length > 30 Then errors.Add("Il telefono e troppo lungo.")
        If CleanCartAddressInput(tbCartCellulareA.Text).Length > 30 Then errors.Add("Il cellulare e troppo lungo.")
        If CleanCartAddressInput(tbCartFaxA.Text).Length > 30 Then errors.Add("Il fax e troppo lungo.")
        If CleanCartAddressInput(tbCartNote.Text).Length > 255 Then errors.Add("Le note sono troppo lunghe.")
        If CleanCartAddressInput(tbCartNazioneA.Text).Length > 50 Then errors.Add("La nazione e troppo lunga.")

        If errors.Count = 0 Then
            Dim resolvedCap As String = If(hfCartResolvedCap IsNot Nothing, hfCartResolvedCap.Value, "")
            Dim resolvedCity As String = If(hfCartResolvedCity IsNot Nothing, hfCartResolvedCity.Value, "")
            Dim resolvedProvince As String = If(hfCartResolvedProvince IsNot Nothing, hfCartResolvedProvince.Value, "")
            If Not String.Equals(cap, resolvedCap, StringComparison.Ordinal) _
                OrElse Not String.Equals(CleanCartAddressInput(tbCartCittaA.Text), resolvedCity, StringComparison.Ordinal) _
                OrElse Not String.Equals(CleanCartAddressInput(tbCartProvinciaA.Text), resolvedProvince, StringComparison.Ordinal) Then
                errors.Add("Verificare il CAP e selezionare la citta proposta prima di salvare.")
            End If
        End If

        Return errors
    End Function

    Private Sub UpdateCartAddressEditorHint()
        If lblCartAddressEditorHint Is Nothing Then Return

        Dim hints As New List(Of String)
        Dim cap As String = CleanCartAddressInput(tbCartCapA.Text)
        If cap = "" OrElse cap.Length < 5 Then hints.Add("CAP da controllare")
        If CleanCartAddressInput(tbCartProvinciaA.Text) = "" Then hints.Add("citta e provincia da rilevare")
        If CleanCartAddressInput(tbCartTelefonoA.Text) = "" AndAlso CleanCartAddressInput(tbCartCellulareA.Text) = "" Then hints.Add("telefono utile per il corriere")

        If hints.Count = 0 Then
            lblCartAddressEditorHint.Text = "Controllo rapido: indirizzo pronto per il checkout."
        Else
            lblCartAddressEditorHint.Text = "Controllo rapido: " & String.Join(", ", hints.ToArray()) & "."
        End If
    End Sub

    Private Sub ConfigureCartAddressEditor()
        If pnlCartAddressEditor Is Nothing Then Return

        Dim isOpen As Boolean = GetCartAddressEditorOpen()
        Dim mode As String = GetCartAddressEditorMode()
        Dim addressId As Integer = GetCartAddressEditorId()

        pnlCartAddressEditor.Visible = isOpen
        If Not isOpen Then Return

        If hfCartAddressMode IsNot Nothing Then hfCartAddressMode.Value = mode
        If hfCartAddressId IsNot Nothing Then hfCartAddressId.Value = addressId.ToString(CultureInfo.InvariantCulture)
        If litCartAddressEditorTitle IsNot Nothing Then
            litCartAddressEditorTitle.Text = If(mode = "edit", "<h6 class=""fw-semibold"">Modifica indirizzo selezionato</h6>", "<h6 class=""fw-semibold"">Aggiungi nuovo indirizzo</h6>")
        End If
        If btnCartAddressSave IsNot Nothing Then btnCartAddressSave.Text = If(mode = "edit", "Salva modifiche", "Salva nuovo indirizzo")
        If tbCartCittaA IsNot Nothing Then tbCartCittaA.ReadOnly = True
        If tbCartProvinciaA IsNot Nothing Then tbCartProvinciaA.ReadOnly = True
        If lblCartAddressEditorMessage IsNot Nothing AndAlso String.IsNullOrWhiteSpace(lblCartAddressEditorMessage.Text) Then
            SetCartAddressEditorMessage(CartEditorLockMessage, False)
        End If
        UpdateCartAddressEditorHint()
    End Sub

    Private Sub SetControlEnabled(ByVal control As WebControl, ByVal enabled As Boolean)
        If control Is Nothing Then Return
        control.Enabled = enabled
        Dim css As String = If(control.CssClass, "")
        css = css.Replace(" ks-action-disabled", "")
        If Not enabled Then css &= " ks-action-disabled"
        control.CssClass = css.Trim()
        control.Attributes("aria-disabled") = If(enabled, "false", "true")
    End Sub

    Private Function IsCouponApplied() As Boolean
        Return GetSessionInt("BuonoSconto_id", 0) > 0
    End Function

    Private Sub SyncCouponUiState()
        Dim couponApplied As Boolean = IsCouponApplied()
        Dim unlocked As Boolean = Not IsAddressEditModeActive()

        If couponApplied Then
            If TB_BuonoSconto IsNot Nothing AndAlso String.IsNullOrWhiteSpace(TB_BuonoSconto.Text) Then
                TB_BuonoSconto.Text = getBuonoScontoCodice(GetSessionInt("BuonoSconto_id", 0))
            End If

            SetControlEnabled(TB_BuonoSconto, False)
            SetControlEnabled(BT_ApplicaBuonoSconto, False)

            If LB_CancelBuonoSconto IsNot Nothing Then
                LB_CancelBuonoSconto.Visible = True
                SetControlEnabled(LB_CancelBuonoSconto, unlocked)
            End If
        Else
            SetControlEnabled(TB_BuonoSconto, unlocked)
            SetControlEnabled(BT_ApplicaBuonoSconto, unlocked)
            If LB_CancelBuonoSconto IsNot Nothing Then SetControlEnabled(LB_CancelBuonoSconto, unlocked)
        End If
    End Sub

    Private Function GetCartRecentlyViewedIds(ByVal maxCount As Integer) As List(Of Integer)
        Dim result As New List(Of Integer)()
        MergeCartRecentIds(result, Convert.ToString(Session("ks_recent_ids")), maxCount)
        MergeCartRecentIds(result, Convert.ToString(Session("ks_recent_session")), maxCount)

        Dim recentCookie As HttpCookie = Request.Cookies("ks_recent")
        If recentCookie IsNot Nothing Then
            MergeCartRecentIds(result, HttpUtility.UrlDecode(recentCookie.Value), maxCount)
        End If

        Dim sessionCookie As HttpCookie = Request.Cookies("ks_recent_session")
        If sessionCookie IsNot Nothing Then
            MergeCartRecentIds(result, HttpUtility.UrlDecode(sessionCookie.Value), maxCount)
        End If

        Return result
    End Function

    Private Sub MergeCartRecentIds(ByVal target As List(Of Integer), ByVal raw As String, ByVal maxCount As Integer)
        If target Is Nothing OrElse String.IsNullOrWhiteSpace(raw) Then Return

        Dim parts As String() = raw.Split(New Char() {","c}, StringSplitOptions.RemoveEmptyEntries)
        For Each part As String In parts
            If target.Count >= maxCount Then Exit For

            Dim id As Integer = SafeInt(part.Trim(), 0)
            If id > 0 AndAlso Not target.Contains(id) Then target.Add(id)
        Next
    End Sub

    Private Function GetCartArticleIds() As HashSet(Of Integer)
        Dim result As New HashSet(Of Integer)()
        AddCartArticleIdsFromRepeater(result, Repeater1)
        AddCartArticleIdsFromRepeater(result, gvArticoliGratis)
        Return result
    End Function

    Private Sub AddCartArticleIdsFromRepeater(ByVal target As HashSet(Of Integer), ByVal repeater As Repeater)
        If target Is Nothing OrElse repeater Is Nothing OrElse repeater.Items Is Nothing Then Return

        For Each item As RepeaterItem In repeater.Items
            If item.ItemType <> ListItemType.Item AndAlso item.ItemType <> ListItemType.AlternatingItem Then Continue For

            Dim tbArtID As TextBox = TryCast(item.FindControl("tbArtID"), TextBox)
            Dim id As Integer = SafeInt(If(tbArtID IsNot Nothing, tbArtID.Text, Nothing), 0)
            If id > 0 Then target.Add(id)
        Next
    End Sub

Private Function CartRecommendationSelectFields() As String
        Return "v.id, COALESCE(v.TCid,-1) AS TCid, v.Codice, v.Descrizione1, v.Descrizione2, " &
               "IFNULL(v.MarcheDescrizione,'') AS MarcheDescrizione, IFNULL(v.CategorieDescrizione,'') AS CategorieDescrizione, " &
               "v.Img1, COALESCE(v.Prezzo,0) AS Prezzo, " & CartRecommendationGrossSql() & " AS PrezzoIvato, " &
               "COALESCE(v.InOfferta,0) AS InOfferta, COALESCE(v.visite,0) AS Visite, " &
               "GREATEST(0,COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0)) AS RecommendationAvailable "
    End Function

    Private Function CartRecommendationGrossSql() As String
        Return StorefrontEffectivePriceSqlBuilder.BuildEffectiveGrossExpression(
            "v.Prezzo", "v.PrezzoIvato", "v.IdIvaRC", "v.ValoreIvaRC",
            "@ksRcEnabled", "@ksHasVatOverride", "@ksVatOverride")
    End Function

    Private Function LoadCartRecommendationPool(ByVal maxItems As Integer, ByVal cartIds As HashSet(Of Integer),
                                                ByVal filter As String, ByVal score As String,
                                                Optional ByVal recentOrder As Boolean = False) As DataTable
        Dim priceContext As StorefrontPriceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current)
        If priceContext Is Nothing OrElse IsCheckoutStepVisible() OrElse IsCartEmptyState() Then Return Nothing
        Dim excluded As New List(Of String)()
        If cartIds IsNot Nothing Then
            For Each id As Integer In cartIds
                If id > 0 Then excluded.Add(id.ToString(CultureInfo.InvariantCulture))
            Next
        End If
        Dim exclusion As String = If(excluded.Count = 0, "", "AND v.id NOT IN (" & String.Join(",", excluded.ToArray()) & ") ")
        Dim selectedBase As String = If(priceContext.IsVatIncluded, CartRecommendationGrossSql(), "COALESCE(v.Prezzo,0)")
        ' WHERE eligibility is evaluated before ROW_NUMBER; LIMIT never consumes an ineligible variant.
        Dim sql As String = "SELECT * FROM (SELECT " & CartRecommendationSelectFields() & ", " & score & " AS RecommendationScore, " &
            "ROW_NUMBER() OVER (PARTITION BY v.id ORDER BY COALESCE(v.TCid,-1) ASC) AS RecommendationVariant " &
            "FROM vsuperarticoli v INNER JOIN articoli aBase ON aBase.id=v.id " &
            "INNER JOIN (SELECT ArticoliId,TCId,MAX(COALESCE(Giacenza,0)) AS Giacenza,MAX(COALESCE(Impegnata,0)) AS Impegnata " &
            "FROM articoli_giacenze WHERE MagazziniId=1 GROUP BY ArticoliId,TCId HAVING COUNT(*)=1) stk " &
            "ON stk.ArticoliId=v.id AND stk.TCId=COALESCE(v.TCid,-1) " &
            "WHERE v.NListino=@listino AND aBase.Abilitato=1 AND COALESCE(v.Export,0)<>0 AND v.id>0 " &
            "AND (COALESCE(v.TCid,-1)=-1 OR (v.TCid>0 AND EXISTS(SELECT 1 FROM articoli_tagliecolori validTc " &
            "WHERE validTc.id=v.TCid AND validTc.ArticoliId=v.id))) AND " & CartRecommendationStockWhere() &
            " AND " & selectedBase & ">0 " & exclusion & "AND (" & filter & ") " &
            ") chosen WHERE RecommendationVariant=1 ORDER BY RecommendationScore " & If(recentOrder, "ASC", "DESC") &
            ", InOfferta DESC, RecommendationAvailable DESC, Visite DESC, id DESC LIMIT " & Math.Min(8, Math.Max(1, maxItems)).ToString(CultureInfo.InvariantCulture)
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            Using cmd As New MySqlCommand(sql, conn)
                cmd.Parameters.AddWithValue("@listino", priceContext.PriceListId)
                cmd.Parameters.AddWithValue("@ksRcEnabled", If(priceContext.ReverseChargeEnabled, 1, 0))
                cmd.Parameters.AddWithValue("@ksHasVatOverride", If(priceContext.VatOverride.HasValue, 1, 0))
                cmd.Parameters.AddWithValue("@ksVatOverride", priceContext.VatOverride.GetValueOrDefault())
                Using da As New MySqlDataAdapter(cmd)
                    Dim dt As New DataTable()
                    conn.Open()
                    da.Fill(dt)
                    Return dt
                End Using
            End Using
        End Using
    End Function

Private Function CartRecommendationStockWhere() As String
        Return "GREATEST(0,COALESCE(stk.Giacenza,0)-COALESCE(stk.Impegnata,0))>=1"
    End Function

Private Function LoadCartRecentlyViewedProducts(ByVal maxItems As Integer, ByVal cartIds As HashSet(Of Integer)) As DataTable
        Dim recentIds As List(Of Integer) = GetCartRecentlyViewedIds(40)
        If recentIds.Count = 0 Then Return Nothing

        Dim safeIds As New List(Of Integer)()
        For Each id As Integer In recentIds
            If id > 0 AndAlso Not cartIds.Contains(id) AndAlso Not safeIds.Contains(id) Then safeIds.Add(id)
            If safeIds.Count >= 40 Then Exit For
        Next
        If safeIds.Count = 0 Then Return Nothing

        Dim orderParts As New List(Of String)()
        For i As Integer = 0 To safeIds.Count - 1
            orderParts.Add("WHEN " & safeIds(i).ToString(CultureInfo.InvariantCulture) & " THEN " & i.ToString(CultureInfo.InvariantCulture))
        Next

        Return LoadCartRecommendationPool(maxItems, cartIds,
            "v.id IN (" & String.Join(",", safeIds.ToArray()) & ")",
            "CASE v.id " & String.Join(" ", orderParts.ToArray()) & " ELSE 9999 END", True)
    End Function

Private Function LoadCartFallbackRecommendations(ByVal maxItems As Integer, ByVal cartIds As HashSet(Of Integer)) As DataTable
        If cartIds Is Nothing OrElse cartIds.Count = 0 Then Return Nothing

        Dim ids As New List(Of Integer)()
        For Each id As Integer In cartIds
            If id > 0 AndAlso Not ids.Contains(id) Then ids.Add(id)
            If ids.Count >= 40 Then Exit For
        Next
        If ids.Count = 0 Then Return Nothing

        Dim idsCsv As String = String.Join(",", ids.ToArray())
        Dim seedWhere As String = "seed.NListino=@listino AND COALESCE(seed.id,0) IN (" & idsCsv & ")"
        Dim categoryMatch As String = "COALESCE(v.CategorieId,0)>0 AND v.CategorieId IN (SELECT DISTINCT seed.CategorieId FROM vsuperarticoli seed WHERE " & seedWhere & " AND COALESCE(seed.CategorieId,0)>0)"
        Dim typeMatch As String = "COALESCE(v.TipologieId,0)>0 AND v.TipologieId IN (SELECT DISTINCT seed.TipologieId FROM vsuperarticoli seed WHERE " & seedWhere & " AND COALESCE(seed.TipologieId,0)>0)"
        Dim brandMatch As String = "COALESCE(v.MarcheId,0)>0 AND v.MarcheId IN (SELECT DISTINCT seed.MarcheId FROM vsuperarticoli seed WHERE " & seedWhere & " AND COALESCE(seed.MarcheId,0)>0)"
        Dim sectorMatch As String = "COALESCE(v.SettoriId,0)>0 AND v.SettoriId IN (SELECT DISTINCT seed.SettoriId FROM vsuperarticoli seed WHERE " & seedWhere & " AND COALESCE(seed.SettoriId,0)>0)"
        Dim relevance As String = _
            "(CASE WHEN " & categoryMatch & " THEN 8 ELSE 0 END + " & _
            "CASE WHEN " & typeMatch & " THEN 4 ELSE 0 END + " & _
            "CASE WHEN " & brandMatch & " THEN 3 ELSE 0 END + " & _
            "CASE WHEN " & sectorMatch & " THEN 1 ELSE 0 END)"

        Return LoadCartRecommendationPool(maxItems, cartIds,
            "(" & categoryMatch & ") OR (" & typeMatch & ") OR (" & brandMatch & ") OR (" & sectorMatch & ")", relevance)
    End Function

Private Function LoadCatalogFallbackRecommendations(ByVal maxItems As Integer, ByVal cartIds As HashSet(Of Integer)) As DataTable
        Return LoadCartRecommendationPool(maxItems, cartIds, "1=1", "0")
    End Function

Private Function LoadCartRecommendations(ByVal maxItems As Integer, ByRef title As String) As DataTable
        title = "Visti di recente"
        If IsCheckoutStepVisible() OrElse IsCartEmptyState() Then Return Nothing
        Dim cartIds As HashSet(Of Integer) = GetCartArticleIds()
        Dim promotionBatch As IProductPromotionEligibilityBatch = Nothing
        Dim items As DataTable = PrepareCartRecommendationRows(LoadCartRecentlyViewedProducts(maxItems, cartIds), maxItems, promotionBatch)
        If items IsNot Nothing AndAlso items.Rows.Count > 0 Then Return items
        title = "Potrebbe interessarti anche"
        items = PrepareCartRecommendationRows(LoadCartFallbackRecommendations(maxItems, cartIds), maxItems, promotionBatch)
        If items IsNot Nothing AndAlso items.Rows.Count > 0 Then Return items
        Return PrepareCartRecommendationRows(LoadCatalogFallbackRecommendations(maxItems, cartIds), maxItems, promotionBatch)
    End Function

    Private Function CreateCartRecommendationPromotionBatch(ByVal priceContext As StorefrontPriceDisplayContext) As IProductPromotionEligibilityBatch
        Dim eligibility As ProductPromotionEligibilityContext = ProductPromotionEligibilityResolver.CreateContext(
            HttpContext.Current, priceContext.CompanyId, priceContext.PriceListId, 0)
        Return ProductPromotionEligibilityResolver.CreateBatch(
            ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString, eligibility)
    End Function

    Private Function PrepareCartRecommendationRows(ByVal items As DataTable, ByVal maxItems As Integer,
                                                   ByRef promotionBatch As IProductPromotionEligibilityBatch) As DataTable
        If items Is Nothing OrElse items.Rows.Count = 0 Then Return Nothing
        Dim priceContext As StorefrontPriceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current)
        If priceContext Is Nothing Then Return Nothing
        If Not items.Columns.Contains("CartRecommendationDisplayPrice") Then items.Columns.Add("CartRecommendationDisplayPrice", GetType(String))
        Dim usable As DataTable = items.Clone()
        Dim seen As New HashSet(Of Integer)()
        For Each row As DataRow In items.Rows
            Dim id As Integer = SafeInt(row("id"), 0)
            Dim tc As Integer = SafeInt(row("TCid"), -1)
            If id <= 0 OrElse (tc <> -1 AndAlso tc <= 0) OrElse seen.Contains(id) Then Continue For
            Dim net As Decimal = 0D
            Dim gross As Decimal = 0D
            If Not TryReadDatabaseDecimal(row("Prezzo"), net) Then Continue For
            If Not TryReadDatabaseDecimal(row("PrezzoIvato"), gross) Then gross = 0D
            Dim selected As Nullable(Of Decimal) = priceContext.SelectPrice(net, gross)
            If Not selected.HasValue Then Continue For
            Dim displayPrice As Decimal = selected.Value
            If net > 0D AndAlso gross > 0D Then
                If promotionBatch Is Nothing Then promotionBatch = CreateCartRecommendationPromotionBatch(priceContext)
                Dim model As ProductPromotionDisplayModel = ProductPromotionDisplayHelper.BuildForProduct(promotionBatch, id, tc, net, gross, Not priceContext.IsVatIncluded)
                If model IsNot Nothing AndAlso model.HasDefaultQuantityOffer Then
                    displayPrice = If(priceContext.IsVatIncluded, model.BestDefaultQuantityPriceGross, model.BestDefaultQuantityPriceNet)
                End If
            End If
            If displayPrice <= 0D Then Continue For
            row("CartRecommendationDisplayPrice") = UiPriceFormatter.FormatStorefrontValue(displayPrice)
            If String.IsNullOrWhiteSpace(RenderCartRecommendationCard(row)) Then Continue For
            seen.Add(id)
            usable.ImportRow(row)
            If usable.Rows.Count >= Math.Min(8, Math.Max(1, maxItems)) Then Exit For
        Next
        Return usable
    End Function

    Private Function RenderCartRecommendationCard(ByVal row As DataRow) As String
        If row Is Nothing Then Return ""

        Dim title As String = CartRecommendationTitle(row)
        Dim url As String = CartRecommendationUrl(row)
        Dim imageUrl As String = CartRecommendationImage(row)
        Dim meta As String = CartRecommendationMeta(row)
        Dim price As String = CartRecommendationPrice(row)

        If SafeInt(row("id"), 0) <= 0 OrElse String.IsNullOrWhiteSpace(price) OrElse String.IsNullOrWhiteSpace(title) OrElse String.IsNullOrWhiteSpace(url) OrElse String.IsNullOrWhiteSpace(imageUrl) Then Return ""

        Dim sb As New StringBuilder()
        sb.Append("<article class=""ks-rv-card"">")
        sb.Append("<a class=""ks-rv-image-link"" href=""").Append(HttpUtility.HtmlAttributeEncode(url)).Append(""">")
        sb.Append("<span class=""ks-rv-image-box"" data-placeholder=""Immagine non disponibile"">")
        sb.Append("<img src=""").Append(HttpUtility.HtmlAttributeEncode(imageUrl)).Append(""" alt=""").Append(HttpUtility.HtmlAttributeEncode(title)).Append(""" loading=""lazy"" width=""180"" height=""180"" onerror=""this.style.display='none';this.parentNode.className=this.parentNode.className+' is-missing';"" />")
        sb.Append("</span></a>")
        sb.Append("<div class=""ks-rv-body"">")
        If Not String.IsNullOrWhiteSpace(meta) Then
            sb.Append("<p class=""ks-rv-code"">").Append(HttpUtility.HtmlEncode(meta)).Append("</p>")
        End If
        sb.Append("<h3 class=""ks-rv-name""><a href=""").Append(HttpUtility.HtmlAttributeEncode(url)).Append(""">")
        sb.Append(HttpUtility.HtmlEncode(ThemeManager.CompactText(title, 72))).Append("</a></h3>")
        If Not String.IsNullOrWhiteSpace(price) Then
            sb.Append("<div class=""ks-rv-price"">").Append(HttpUtility.HtmlEncode(price)).Append("</div>")
        End If
        sb.Append("<a class=""ks-rv-link"" href=""").Append(HttpUtility.HtmlAttributeEncode(url)).Append(""">Vedi prodotto</a>")
        sb.Append("</div></article>")
        Return sb.ToString()
    End Function

    Private Function RenderCartRecommendationsSection(ByVal items As DataTable, ByVal title As String, ByVal maxCards As Integer) As String
        If items Is Nothing OrElse items.Rows.Count = 0 Then Return ""

        Dim cards As New StringBuilder()
        Dim seenIds As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim seenCodes As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim seenUrls As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim seenNames As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        Dim renderedCount As Integer = 0

        For Each row As DataRow In items.Rows
            If CartRecommendationIsDuplicate(row, seenIds, seenCodes, seenUrls, seenNames) Then Continue For
            Dim card As String = RenderCartRecommendationCard(row)
            If Not String.IsNullOrWhiteSpace(card) Then
                cards.Append(card)
                renderedCount += 1
                If renderedCount >= Math.Max(1, maxCards) Then Exit For
            End If
        Next
        If cards.Length = 0 Then Return ""

        Dim subtitle As String = If(String.Equals(title, "Potrebbe interessarti anche", StringComparison.OrdinalIgnoreCase), _
                                    "Altri prodotti del negozio.", _
                                    "Prodotti che hai consultato di recente.")

        Dim sb As New StringBuilder()
        sb.Append("<style>.ks-rv-section a:focus-visible{outline:3px solid currentColor;outline-offset:3px;transition:none}</style>")
        sb.Append("<section class=""ks-rv-section"" aria-labelledby=""ks-rv-title"">")
        sb.Append("<div class=""ks-rv-container"">")
        sb.Append("<div class=""ks-rv-head""><div>")
        sb.Append("<p class=""ks-rv-eyebrow"">Suggerimenti per te</p>")
        sb.Append("<h2 id=""ks-rv-title"">").Append(HttpUtility.HtmlEncode(title)).Append("</h2>")
        sb.Append("<p class=""ks-rv-subtitle"">").Append(HttpUtility.HtmlEncode(subtitle)).Append("</p>")
        sb.Append("</div></div>")
        sb.Append("<div class=""ks-rv-grid"">").Append(cards.ToString()).Append("</div>")
        sb.Append("</div></section>")
        Return sb.ToString()
    End Function

    Private Sub BindCartRecentlyViewed()
        Try
            If RecommendedProductsPanel Is Nothing OrElse RecommendedProductsHtml Is Nothing Then Return

            RecommendedProductsPanel.Visible = False
            RecommendedProductsHtml.Text = ""
            If IsCheckoutStepVisible() OrElse IsCartEmptyState() Then Return

            Dim recommendationTitle As String = "Visti di recente"
            Dim items As DataTable = LoadCartRecommendations(16, recommendationTitle)
            Dim html As String = RenderCartRecommendationsSection(items, recommendationTitle, 8)
            If String.IsNullOrWhiteSpace(html) Then Return

            RecommendedProductsHtml.Text = html
            RecommendedProductsPanel.Visible = True
        Catch ex As Exception
            If RecommendedProductsPanel IsNot Nothing Then RecommendedProductsPanel.Visible = False
            If RecommendedProductsHtml IsNot Nothing Then RecommendedProductsHtml.Text = ""
            Try
                KeepStoreLog.Error("carrello.aspx", "Errore BindCartRecentlyViewed", ex, HttpContext.Current)
            Catch
            End Try
        End Try
    End Sub

    Private Sub ApplyCartAddressEditorLock()
        Dim unlocked As Boolean = Not IsAddressEditModeActive()

        SetControlEnabled(btContinua, unlocked)
        SetControlEnabled(btAggiorna, unlocked)
        SetControlEnabled(btSvuota, unlocked)
        SetControlEnabled(btCompleta, unlocked)
        SetControlEnabled(TB_BuonoSconto, unlocked)
        SetControlEnabled(BT_ApplicaBuonoSconto, unlocked)
        SetControlEnabled(LB_CancelBuonoSconto, unlocked)
        SetControlEnabled(LstScegliIndirizzo, unlocked)
        SetControlEnabled(btnCartAddressAdd, unlocked)
        SetControlEnabled(btnCartAddressEdit, unlocked)
        SetControlEnabled(gvVettoriPromo, unlocked)
        SetControlEnabled(gvVettori, unlocked)
        ' La casella dell'assicurazione resta spenta se il vettore letto in questa richiesta non la offre.
        SetControlEnabled(cbAssicurazione, unlocked AndAlso (Not _insuranceKnown OrElse _insuranceAvailable))
        SetControlEnabled(gvPagamento, unlocked)
        SetControlEnabled(btnVaiConfermaOrdine, unlocked)
        SetControlEnabled(btInviaOrdine, unlocked)
        SetControlEnabled(btSalvaPreventivo, unlocked)
        If open1 IsNot Nothing Then
            open1.Visible = unlocked
            open1.Attributes("aria-disabled") = If(unlocked, "false", "true")
        End If
        ApplyCartLineItemLock(unlocked)
        ApplyCheckoutStepperNavigation()
        SyncCouponUiState()
    End Sub

    Private Function IsAddressEditorActionAllowed(ByVal sender As Object) As Boolean
        If Not GuardCartSessionForSensitiveAction() Then Return False
        If Not IsAddressEditModeActive() Then Return True
        If sender Is btnCartAddressSave OrElse sender Is btnCartAddressCancel OrElse sender Is tbCartCapA OrElse sender Is ddlCartCittaA Then Return True

        SetCartAddressEditorMessage(CartEditorLockMessage, True)
        ConfigureCartAddressEditor()
        ApplyCheckoutStepperNavigation()
        Return False
    End Function

    Private Sub ApplyCartLineItemLock(ByVal unlocked As Boolean)
        ApplyRepeaterItemLock(Repeater1, unlocked)
        ApplyRepeaterItemLock(gvArticoliGratis, unlocked)
    End Sub

    Private Sub ApplyRepeaterItemLock(ByVal repeater As Repeater, ByVal unlocked As Boolean)
        If repeater Is Nothing Then Return
        For Each item As RepeaterItem In repeater.Items
            If item.ItemType <> ListItemType.Item AndAlso item.ItemType <> ListItemType.AlternatingItem Then Continue For
            SetQuantityWrapLocked(TryCast(item.FindControl("qtyWrap"), HtmlGenericControl), Not unlocked)
            SetControlEnabled(TryCast(item.FindControl("tbQta"), WebControl), unlocked)
            SetControlEnabled(TryCast(item.FindControl("LB_Aggiorna"), WebControl), unlocked)
            SetControlEnabled(TryCast(item.FindControl("LB_Delete"), WebControl), unlocked)
        Next
    End Sub

    Private Sub SetQuantityWrapLocked(ByVal wrap As HtmlGenericControl, ByVal locked As Boolean)
        If wrap Is Nothing Then Return

        Dim css As String = If(wrap.Attributes("class"), "")
        css = css.Replace(" ks-qty-locked", "")
        If locked Then css &= " ks-qty-locked"
        wrap.Attributes("class") = css.Trim()
        wrap.Attributes("aria-disabled") = If(locked, "true", "false")
        wrap.Attributes("data-ks-qty-locked") = If(locked, "true", "false")
    End Sub

    Private Sub SetCartMainWrapHidden(ByVal hidden As Boolean)
        If CartItemsWrap Is Nothing Then Return

        Dim css As String = If(CartItemsWrap.Attributes("class"), "")
        css = css.Replace(" d-none", "")
        If hidden Then css &= " d-none"
        CartItemsWrap.Attributes("class") = css.Trim()
    End Sub

    Private Function CheckoutStepIsConfirm() As Boolean
        Return String.Equals(Convert.ToString(Session(SessCheckoutStep)), "confirm", StringComparison.Ordinal)
    End Function

    Private Sub ApplyCheckoutStepUi()
        If _cartReadUnavailable Then Return
        If IsCartEmptyState() Then
            SetCheckoutStep("cart")
            If tOrdine IsNot Nothing Then tOrdine.Visible = False
            SetCartMainWrapHidden(True)
            If CartSummaryColumn IsNot Nothing Then CartSummaryColumn.Visible = False
            If pnlCheckoutConfirm IsNot Nothing Then pnlCheckoutConfirm.Visible = False
            ApplyCheckoutStepperNavigation()
            Return
        End If

        If tOrdine Is Nothing OrElse Not tOrdine.Visible Then
            SetCheckoutStep("cart")
            SetCartMainWrapHidden(False)
            If CartSummaryColumn IsNot Nothing Then CartSummaryColumn.Visible = True
            If pnlCheckoutConfirm IsNot Nothing Then pnlCheckoutConfirm.Visible = False
            ApplyCheckoutStepperNavigation()
            Return
        End If

        Dim isConfirm As Boolean = CheckoutStepIsConfirm()
        SetCartMainWrapHidden(True)
        If CartSummaryColumn IsNot Nothing Then CartSummaryColumn.Visible = False
        If pnlCheckoutConfirm IsNot Nothing Then pnlCheckoutConfirm.Visible = isConfirm
        If pSpedizione IsNot Nothing Then pSpedizione.Visible = Not isConfirm
        If pAssicurazione IsNot Nothing Then pAssicurazione.Visible = Not isConfirm
        If pPagamento IsNot Nothing Then pPagamento.Visible = Not isConfirm
        If PnlFatturazione IsNot Nothing Then PnlFatturazione.Visible = Not isConfirm
        If PnlSpedizione IsNot Nothing Then PnlSpedizione.Visible = Not isConfirm
        If Panel_Note IsNot Nothing Then Panel_Note.Visible = Not isConfirm
        If btnVaiConfermaOrdine IsNot Nothing Then btnVaiConfermaOrdine.Visible = Not isConfirm
        If btInviaOrdine IsNot Nothing Then btInviaOrdine.Visible = isConfirm
        If btSalvaPreventivo IsNot Nothing Then btSalvaPreventivo.Visible = False

        If isConfirm Then BindCheckoutConfirmSummary()
        ApplyCheckoutStepperNavigation()
    End Sub

    Private Sub ApplyCheckoutStepperNavigation()
        Dim checkoutVisible As Boolean = tOrdine IsNot Nothing AndAlso tOrdine.Visible
        Dim isConfirm As Boolean = checkoutVisible AndAlso CheckoutStepIsConfirm()
        Dim editorUnlocked As Boolean = Not IsAddressEditModeActive()

        ConfigureCheckoutStepLink(lnkCheckoutStep1, 1, Not checkoutVisible, checkoutVisible AndAlso editorUnlocked)
        ConfigureCheckoutStepLink(lnkCheckoutStep2, 2, checkoutVisible AndAlso Not isConfirm, checkoutVisible AndAlso isConfirm AndAlso editorUnlocked)
        ConfigureCheckoutStepLink(lnkCheckoutStep3, 3, isConfirm, checkoutVisible AndAlso Not isConfirm AndAlso editorUnlocked)
    End Sub

    Private Sub ConfigureCheckoutStepLink(ByVal link As LinkButton, ByVal stepNumber As Integer, ByVal isCurrent As Boolean, ByVal isInteractive As Boolean)
        If link Is Nothing Then Return

        Dim css As String = CheckoutStepTextClass(stepNumber) & " ks-checkout-step-link"
        If Not isInteractive Then css &= " ks-checkout-step-disabled"

        link.CssClass = css.Trim()
        link.Enabled = isInteractive
        link.Attributes("aria-disabled") = If(isInteractive, "false", "true")
        link.Attributes.Remove("aria-current")
        If isCurrent Then link.Attributes("aria-current") = "step"
    End Sub

    Private Function LabelText(ByVal label As Label) As String
        If label Is Nothing Then Return ""
        Return label.Text.Trim()
    End Function

    Private Function GetConfirmedMethodDescription(ByVal grid As GridView, ByVal methodId As Integer, ByVal radioId As String) As String
        If grid Is Nothing Then Return ""
        For Each row As GridViewRow In grid.Rows
            If row.RowType <> DataControlRowType.DataRow Then Continue For
            If row.RowIndex >= grid.DataKeys.Count OrElse
               SafeIntFromDb(grid.DataKeys(row.RowIndex).Value, 0) <> methodId Then Continue For
            Dim radio As WebControl = TryCast(row.FindControl(radioId), WebControl)
            If radio IsNot Nothing AndAlso RbGetChecked(radio) AndAlso RbGetEnabled(radio) Then
                Return HttpUtility.HtmlDecode(If(radio.Attributes("aria-label"), "")).Trim()
            End If
        Next
        Return ""
    End Function

    Private Sub BindCheckoutConfirmSummary()
        Dim authoritativeDraft As CheckoutDraftState = Nothing
        Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
        ' La pagina ricorda quale bozza sta mostrando: all'invio si verifica che sia ancora quella corrente.
        CapturePostedShownDraftKey()
        ViewState.Remove(CHECKOUT_SHOWN_DRAFT_VIEWSTATE_KEY)
        If identity IsNot Nothing AndAlso identity.IsComplete AndAlso
           CheckoutDraftService.TryReadSelectionForRetry(HttpContext.Current, identity, authoritativeDraft) Then
            ViewState(CHECKOUT_SHOWN_DRAFT_VIEWSTATE_KEY) = authoritativeDraft.Fingerprint
            SetCartShippingAddressId(authoritativeDraft.ShippingAddressId)
            SetCartShippingAddressIsManual(authoritativeDraft.ShippingAddressId > 0)
            ApplyCurrentShippingAddress()
            If lblTotale IsNot Nothing Then lblTotale.Text = FormatCurrencyIt(CDbl(authoritativeDraft.Total))
        End If
        If lblConfirmBillingName IsNot Nothing Then lblConfirmBillingName.Text = LabelText(lblTab_RagioneSociale) & " " & LabelText(lblTab_Nome)
        If lblConfirmBillingAddress IsNot Nothing Then lblConfirmBillingAddress.Text = (LabelText(lblTab_Indirizzo) & " - " & LabelText(lblTab_Cap) & " " & LabelText(lblTab_Citta) & " " & LabelText(lblTab_Provincia)).Trim()
        If lblConfirmShippingName IsNot Nothing Then lblConfirmShippingName.Text = LabelText(lblTab_RagioneSocialeSpedizione) & " " & LabelText(lblTab_NomeSpedizione)
        If lblConfirmShippingAddress IsNot Nothing Then lblConfirmShippingAddress.Text = (LabelText(lblTab_IndirizzoSpedizione) & " - " & LabelText(lblTab_CapSpedizione) & " " & LabelText(lblTab_CittaSpedizione) & " " & LabelText(lblTab_ProvinciaSpedizione)).Trim()
        Dim shippingDescription As String = ""
        Dim paymentDescription As String = ""
        If authoritativeDraft IsNot Nothing Then
            shippingDescription = GetConfirmedMethodDescription(gvVettoriPromo, authoritativeDraft.DeliveryMethodId, "rbSpedizione")
            If shippingDescription = "" Then shippingDescription = GetConfirmedMethodDescription(gvVettori, authoritativeDraft.DeliveryMethodId, "rbSpedizione")
            Dim freeCarrierId As Integer
            If shippingDescription = "" AndAlso rbSpedizioneGratis IsNot Nothing AndAlso
               RbGetChecked(rbSpedizioneGratis) AndAlso RbGetEnabled(rbSpedizioneGratis) AndAlso
               Integer.TryParse(rbSpedizioneGratis.Value, freeCarrierId) AndAlso
               freeCarrierId = authoritativeDraft.DeliveryMethodId Then shippingDescription = "Spedizione gratuita"
            paymentDescription = GetConfirmedMethodDescription(gvPagamento, authoritativeDraft.PaymentMethodId, "rbPagamento")
        End If
        If lblConfirmShippingMethod IsNot Nothing Then lblConfirmShippingMethod.Text = Server.HtmlEncode(If(shippingDescription <> "", shippingDescription, "Descrizione non disponibile: verifica in Modifica spedizione e pagamento."))
        If lblConfirmPaymentMethod IsNot Nothing Then lblConfirmPaymentMethod.Text = Server.HtmlEncode(If(paymentDescription <> "", paymentDescription, "Descrizione non disponibile: verifica in Modifica spedizione e pagamento."))
        If lblConfirmNotes IsNot Nothing Then lblConfirmNotes.Text = If(txtNoteSpedizione IsNot Nothing AndAlso CleanCartAddressInput(txtNoteSpedizione.Text) <> "", Server.HtmlEncode(CleanCartAddressInput(txtNoteSpedizione.Text)), "Nessuna nota")
        If lblConfirmTotal IsNot Nothing Then lblConfirmTotal.Text = If(lblTotale IsNot Nothing, lblTotale.Text, "")
    End Sub

    Private Function ValidateCheckoutBeforeConfirm() As Boolean
        If GetLoginIdSafe(0) <= 0 Then
            Session.Item("StavonelCarrello") = 1
            SafeRedirectLocal("/carrello.aspx?loginrequired=1#ksCartLoginRequired")
            Return False
        End If

        If GetCartAddressEditorOpen() Then
            SetCartAddressEditorMessage(CartEditorLockMessage, True)
            Return False
        End If

        ApplyCurrentShippingAddress()
        If IsBlankLabel(lblTab_CapSpedizione) OrElse IsBlankLabel(lblTab_CittaSpedizione) OrElse IsBlankLabel(lblTab_ProvinciaSpedizione) Then
            SetAddressSelectionMessage("Completa un indirizzo di spedizione valido prima di rivedere l'ordine.")
            Return False
        End If

        If tbVettoriId IsNot Nothing AndAlso CleanCartAddressInput(tbVettoriId.Text) = "" Then
            SetAddressSelectionMessage("Seleziona un metodo di spedizione prima di rivedere l'ordine.")
            Return False
        End If

        If tbPagamenti IsNot Nothing AndAlso CleanCartAddressInput(tbPagamenti.Text) = "" Then
            SetAddressSelectionMessage("Seleziona un metodo di pagamento prima di rivedere l'ordine.")
            Return False
        End If

        If Not ValidateOrderNotesLength() Then Return False

        Return True
    End Function

    Private Function LoadAlternativeAddressRow(ByVal utentiId As Integer, ByVal addressId As Integer) As DataRow
        If utentiId <= 0 OrElse addressId <= 0 Then Return Nothing
        Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
        If identity Is Nothing OrElse Not identity.IsComplete OrElse identity.UtentiId <> utentiId Then Return Nothing
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()
            If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then Return Nothing
            Dim table As DataTable = CheckoutAddressService.LoadAlternativeAddresses(conn, Nothing, identity)
            For Each row As DataRow In table.Rows
                If SafeIntFromDb(row("Id"), 0) = addressId Then Return row
            Next
        End Using
        Return Nothing
    End Function

    Private Sub FillCartAddressEditor(ByVal row As DataRow)
        If row Is Nothing Then Return
        tbCartRagioneSocialeA.Text = DbText(row("RagioneSocialeA"))
        tbCartNomeA.Text = DbText(row("NomeA"))
        tbCartIndirizzoA.Text = DbText(row("IndirizzoA"))
        tbCartCapA.Text = DbText(row("CapA"))
        tbCartCittaA.Text = ""
        tbCartProvinciaA.Text = ""
        tbCartZona.Text = DbText(row("Zona"))
        tbCartTelefonoA.Text = DbText(row("TelefonoA"))
        tbCartCellulareA.Text = DbText(row("CellulareA"))
        tbCartFaxA.Text = DbText(row("FaxA"))
        tbCartNote.Text = DbText(row("Note"))
        tbCartNazioneA.Text = If(DbText(row("NazioneA")) = "", "IT", DbText(row("NazioneA")))
        chkCartAddressUseForOrder.Checked = True
        Dim pref As Integer = 0
        Integer.TryParse(DbText(row("Predefinito")), pref)
        chkCartAddressSetDefault.Checked = (pref = 1)
        ResolveCartAddressCap(GetCartCityOptionKey(DbText(row("CittaA")), DbText(row("ProvinciaA"))))
    End Sub

    Private Sub AddCartAddressParameters(ByVal cmd As MySqlCommand, ByVal utentiId As Integer, ByVal includeDefault As Boolean, ByVal setDefault As Boolean)
        cmd.Parameters.AddWithValue("@UtentiId", utentiId)
        cmd.Parameters.AddWithValue("@RagioneSocialeA", CleanCartAddressInput(tbCartRagioneSocialeA.Text))
        cmd.Parameters.AddWithValue("@NomeA", CleanCartAddressInput(tbCartNomeA.Text))
        cmd.Parameters.AddWithValue("@IndirizzoA", CleanCartAddressInput(tbCartIndirizzoA.Text))
        cmd.Parameters.AddWithValue("@CapA", CleanCartAddressInput(tbCartCapA.Text))
        cmd.Parameters.AddWithValue("@CittaA", CleanCartAddressInput(tbCartCittaA.Text))
        cmd.Parameters.AddWithValue("@ProvinciaA", CleanCartAddressInput(tbCartProvinciaA.Text))
        cmd.Parameters.AddWithValue("@Zona", CleanCartAddressInput(tbCartZona.Text))
        cmd.Parameters.AddWithValue("@TelefonoA", CleanCartAddressInput(tbCartTelefonoA.Text))
        cmd.Parameters.AddWithValue("@CellulareA", CleanCartAddressInput(tbCartCellulareA.Text))
        cmd.Parameters.AddWithValue("@FaxA", CleanCartAddressInput(tbCartFaxA.Text))
        cmd.Parameters.AddWithValue("@Note", CleanCartAddressInput(tbCartNote.Text))
        cmd.Parameters.AddWithValue("@NazioneA", CleanCartAddressInput(tbCartNazioneA.Text))
        If includeDefault Then cmd.Parameters.AddWithValue("@Predefinito", If(setDefault, 1, 0))
    End Sub

    Private Function SaveCartAddressInline(ByVal utentiId As Integer, ByVal mode As String, ByVal addressId As Integer, ByVal setDefault As Boolean) As Integer
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()
            Using tr As MySqlTransaction = conn.BeginTransaction()
                Try
                    If mode = "edit" AndAlso Not ShippingAddressBelongsToCurrentUser(addressId) Then
                        tr.Rollback()
                        Return 0
                    End If

                    If setDefault Then
                        Using resetCmd As New MySqlCommand("UPDATE utentiindirizzi SET Predefinito=0 WHERE UtenteId=@UtentiId", conn, tr)
                            resetCmd.Parameters.AddWithValue("@UtentiId", utentiId)
                            resetCmd.ExecuteNonQuery()
                        End Using
                    End If

                    If mode = "edit" Then
                        Dim sql As String =
                            "UPDATE utentiindirizzi SET " &
                            "RagioneSocialeA=@RagioneSocialeA, NomeA=@NomeA, IndirizzoA=@IndirizzoA, CapA=@CapA, CittaA=@CittaA, ProvinciaA=@ProvinciaA, " &
                            "Zona=@Zona, TelefonoA=@TelefonoA, CellulareA=@CellulareA, FaxA=@FaxA, Note=@Note, NazioneA=@NazioneA"
                        If setDefault Then sql &= ", Predefinito=@Predefinito"
                        sql &= " WHERE Id=@Id AND UtenteId=@UtentiId"

                        Using cmd As New MySqlCommand(sql, conn, tr)
                            AddCartAddressParameters(cmd, utentiId, setDefault, setDefault)
                            cmd.Parameters.AddWithValue("@Id", addressId)
                            If cmd.ExecuteNonQuery() <> 1 Then
                                tr.Rollback()
                                Return 0
                            End If
                        End Using
                        tr.Commit()
                        Return addressId
                    End If

                    Using cmd As New MySqlCommand("INSERT INTO utentiindirizzi (UtenteId, RagioneSocialeA, NomeA, IndirizzoA, CapA, CittaA, ProvinciaA, Zona, TelefonoA, CellulareA, FaxA, Note, NazioneA, Predefinito) VALUES (@UtentiId, @RagioneSocialeA, @NomeA, @IndirizzoA, @CapA, @CittaA, @ProvinciaA, @Zona, @TelefonoA, @CellulareA, @FaxA, @Note, @NazioneA, @Predefinito); SELECT LAST_INSERT_ID();", conn, tr)
                        AddCartAddressParameters(cmd, utentiId, True, setDefault)
                        Dim newId As Integer = Convert.ToInt32(cmd.ExecuteScalar())
                        tr.Commit()
                        Return newId
                    End Using
                Catch
                    Try
                        tr.Rollback()
                    Catch
                    End Try
                    Throw
                End Try
            End Using
        End Using
    End Function

    Private Function IsBlankLabel(ByVal label As Label) As Boolean
        If label Is Nothing Then Return True
        Return label.Text.Trim() = ""
    End Function

    Private Sub UpdateShippingAddressQualityHint()
        If lblAddressQualityHint Is Nothing Then Return

        Dim missing As New List(Of String)
        If IsBlankLabel(lblTab_CapSpedizione) Then missing.Add("CAP")
        If IsBlankLabel(lblTab_CittaSpedizione) Then missing.Add("citta")
        If IsBlankLabel(lblTab_ProvinciaSpedizione) Then missing.Add("provincia")

        If missing.Count > 0 Then
            lblAddressQualityHint.Text = "Suggerimento: completa " & String.Join(", ", missing.ToArray()) & " prima di confermare l'ordine."
        ElseIf IsBlankLabel(lblTab_TelSpedizione) Then
            lblAddressQualityHint.Text = "Indirizzo quasi pronto: aggiungere un telefono o cellulare aiuta il corriere in caso di consegna."
        Else
            lblAddressQualityHint.Text = "Pronto per il checkout: i dati principali dell'indirizzo sono presenti."
        End If
    End Sub

    Private Function GetLoginIdSafe(Optional ByVal defaultVal As Integer = 0) As Integer
    Dim id As Integer = GetSessionInt(SessLoginId_A, 0)
    If id = 0 Then id = GetSessionInt(SessLoginId_B, 0)

    Session(SessLoginId_A) = id
    Return If(id > 0, id, defaultVal)
    End Function

    Private Function GetListinoSafe(Optional ByVal defaultVal As Integer = 0) As Integer
    Dim l As Integer = GetSessionInt(SessListino_A, 0)
    If l = 0 Then l = GetSessionInt(SessListino_B, 0)

    If l > 0 Then
        Session(SessListino_A) = l
    End If

    Return If(l > 0, l, defaultVal)
    End Function

    Private Function GetListinoSafeString(Optional ByVal defaultVal As String = "") As String
    Dim o As Object = Session(SessListino_A)
    If o Is Nothing OrElse o.ToString().Trim() = "" Then o = Session(SessListino_B)

    Dim s As String = If(o, "").ToString().Trim()
    If s <> "" Then Session(SessListino_A) = s

    If s = "" Then s = defaultVal
    Return s
    End Function

    Private Class PaymentPolicyInfo
        Public OnLine As Integer
        Public ConfermaOrdinePrimaPagamento As Integer
        Public PermettiPagamentoSuccessivo As Integer
        Public InviaEmailOrdinePrimaPagamento As Integer

        Public Sub New()
            OnLine = 0
            ConfermaOrdinePrimaPagamento = 1
            PermettiPagamentoSuccessivo = 1
            InviaEmailOrdinePrimaPagamento = 1
        End Sub
    End Class

    Private Function DefaultPaymentPolicyInfo() As PaymentPolicyInfo
        Return New PaymentPolicyInfo()
    End Function

    Private Function ReadPaymentPolicyInfo(ByVal pagamentoId As Integer) As PaymentPolicyInfo
        Dim info As PaymentPolicyInfo = DefaultPaymentPolicyInfo()
        If pagamentoId <= 0 Then Return info

        Try
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                Using cmd As New MySqlCommand("SELECT COALESCE(OnLine,0) AS OnLine, COALESCE(ConfermaOrdinePrimaPagamento,1) AS ConfermaOrdinePrimaPagamento, COALESCE(PermettiPagamentoSuccessivo,1) AS PermettiPagamentoSuccessivo, COALESCE(InviaEmailOrdinePrimaPagamento,1) AS InviaEmailOrdinePrimaPagamento FROM pagamentitipo WHERE id=@id LIMIT 1", conn)
                    cmd.Parameters.Add("@id", MySqlDbType.Int32).Value = pagamentoId

                    Using dr As MySqlDataReader = cmd.ExecuteReader()
                        If dr.Read() Then
                            info.OnLine = SafeIntFromDb(dr("OnLine"), 0)
                            info.ConfermaOrdinePrimaPagamento = SafeIntFromDb(dr("ConfermaOrdinePrimaPagamento"), 1)
                            info.PermettiPagamentoSuccessivo = SafeIntFromDb(dr("PermettiPagamentoSuccessivo"), 1)
                            info.InviaEmailOrdinePrimaPagamento = SafeIntFromDb(dr("InviaEmailOrdinePrimaPagamento"), 1)
                        End If
                    End Using
                End Using
            End Using
        Catch ex As Exception
            LogEx(ex, "ReadPaymentPolicyInfo")
        End Try

        Return info
    End Function

    Private Function SafeIntFromDb(ByVal value As Object, ByVal defaultValue As Integer) As Integer
        Try
            If value Is Nothing OrElse value Is DBNull.Value Then Return defaultValue
            Dim result As Integer
            If Integer.TryParse(value.ToString(), result) Then Return result
        Catch
        End Try
        Return defaultValue
    End Function

    Private Sub StorePaymentPolicySession(ByVal pagamentoId As Integer)
        Dim info As PaymentPolicyInfo = ReadPaymentPolicyInfo(pagamentoId)
        Session("Ordine_Pagamento_OnLine") = info.OnLine
        Session("Ordine_ConfermaOrdinePrimaPagamento") = info.ConfermaOrdinePrimaPagamento
        Session("Ordine_PermettiPagamentoSuccessivo") = info.PermettiPagamentoSuccessivo
        Session("Ordine_InviaEmailOrdinePrimaPagamento") = info.InviaEmailOrdinePrimaPagamento
    End Sub

    Private Sub LogEx(ByVal ex As Exception, Optional ByVal context As String = "", Optional ByVal sql As String = "")
    Try
        Dim msg As String = "carrello.aspx.vb"
        If context <> "" Then msg &= " [" & context & "]"
        If sql <> "" Then msg &= " SQL=" & sql
        System.Diagnostics.Trace.TraceError(msg & " - " & ex.ToString())
    Catch
    End Try
    End Sub


    Private Function ReadCartRowFromItem(ByVal item As RepeaterItem) As CartRowInfo
    Dim r As New CartRowInfo

    Dim tbQta As TextBox = TryCast(item.FindControl("tbQta"), TextBox)
    Dim tbID As TextBox = TryCast(item.FindControl("tbID"), TextBox)
    Dim tbArtID As TextBox = TryCast(item.FindControl("tbArtID"), TextBox)
    Dim tbTCID As TextBox = TryCast(item.FindControl("tbTCID"), TextBox)

    r.Id = SafeInt(If(tbID IsNot Nothing, tbID.Text, 0), 0)
    r.ArtId = SafeInt(If(tbArtID IsNot Nothing, tbArtID.Text, 0), 0)
    r.TCId = SafeInt(If(tbTCID IsNot Nothing, tbTCID.Text, -1), -1)

    ' CART-QTY-INTEGER-1A: solo cifre 1..9999 (mai il parser dei prezzi); un testo non valido vale 0 e blocca l'aggiornamento.
    Dim parsedQuantity As Integer
    If tbQta IsNot Nothing AndAlso CartQuantityRule.TryParseLineText(tbQta.Text, parsedQuantity) Then r.Qnt = parsedQuantity

    Return r
    End Function

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.Load
        ApplyCartNoStoreHeaders()
        If Not Page.IsPostBack Then CaptureContinueShoppingUrl()

        Dim loginRequiredLoginId As Integer = 0
        If IsLoginRequiredCartRequest() Then
            loginRequiredLoginId = GetSessionInt(SessLoginId_A, 0)
            If loginRequiredLoginId <= 0 Then loginRequiredLoginId = GetSessionInt(SessLoginId_B, 0)
        End If

        If IsLoginRequiredAnonymousFastPath(loginRequiredLoginId) Then
            ApplyLoginRequiredAnonymousFastPath()
        End If

        ' Standard carrello: 30 minuti, allineato a web.config.
        Session.Timeout = 30
        If Session("DESTINAZIONEALTERNATIVA") Is Nothing Then
            Session("DESTINAZIONEALTERNATIVA") = 0
        End If

    Me.MaintainScrollPositionOnPostBack = True

    IvaTipo = GetSessionInt("IvaTipo", 0)
    DispoTipo = GetSessionInt("DispoTipo", 0)
    DispoMinima = GetSessionInt("DispoMinima", 0)

    Dim loginId As Integer = GetSessionInt("LoginId", 0)

    ' Nascondo i pannelli dei dati anagrafici quando non sono loggato
    Dim isLogged As Boolean = (loginId > 0)
    If pnlLoginRequired IsNot Nothing Then
        pnlLoginRequired.Visible = (Not isLogged AndAlso String.Equals(Request.QueryString("loginrequired"), "1", StringComparison.OrdinalIgnoreCase))
        ' CART-PAGE-CLARITY-1A: dopo "Continua" da anonimo il messaggio di accesso va in vista e prende il fuoco (prima la pagina
        ' restava in cima e il riquadro stava a meta carrello).
        If pnlLoginRequired.Visible Then ScriptManager.RegisterStartupScript(Me, Me.GetType(), "focusCartLoginRequired", "setTimeout(function(){var e=document.getElementById('pnlLoginRequired');if(e){e.focus({preventScroll:true});e.scrollIntoView({block:'start'});}},0);", True)
    End If

    If txtNoteSpedizione IsNot Nothing Then
        txtNoteSpedizione.MaxLength = OrderNotesMaxLength
    End If

    Me.pnlFatturazione.Visible = isLogged
    Me.PnlSpedizione.Visible = isLogged
    Me.PnlDestinazione.Visible = False
    Me.Panel_Note.Visible = isLogged

    If IsLoginRequiredAnonymousFastPath(loginId) Then
        ApplyLoginRequiredAnonymousFastPath()
    End If

    If Not Page.IsPostBack Then
        Dim initialPriceCheck As CartPriceRevalidationResult = CartPriceRevalidationHelper.RevalidateCurrentCart(HttpContext.Current, True)
        If initialPriceCheck IsNot Nothing AndAlso (initialPriceCheck.HasChanges OrElse initialPriceCheck.HasBlockingError) Then
            CartPriceRevalidationHelper.StoreResultInSession(HttpContext.Current, initialPriceCheck)
        End If
    End If

    ' Il carrello deve essere bindato anche per utenti anonimi.
    ConfigureCartDataSources()

    ' I dati anagrafici restano invece riservati all'utente loggato.
    If isLogged Then
        Dim utentiId As Integer = GetUtentiIdSafe(0)
        If utentiId > 0 Then
            FillTableInfo()
            If Not Page.IsPostBack Then
                ' A PRG/failure GET has no previous control tree. Rebuild the
                ' authoritative owner-scoped list before PreRender can apply a
                ' fallback and overwrite the selected address id.
                BindLstDestinazioneLstScegliIndirizzo()
            End If
        End If
    End If
    If String.Equals(Request.QueryString("addresserror"), "1", StringComparison.OrdinalIgnoreCase) Then
        SetCheckoutStep("checkout")
        If tOrdine IsNot Nothing Then tOrdine.Visible = True
        SetAddressSelectionMessage(InvalidShippingAddressMessage, True)
        ApplyCheckoutStepUi()
    ElseIf String.Equals(Request.QueryString("noteerror"), "1", StringComparison.OrdinalIgnoreCase) Then
        SetCheckoutStep("checkout")
        If tOrdine IsNot Nothing Then tOrdine.Visible = True
        SetAddressSelectionMessage(OrderNotesLimitMessage)
        ApplyCheckoutStepUi()
    ElseIf String.Equals(Request.QueryString("pricechanged"), "1", StringComparison.OrdinalIgnoreCase) Then
        SetCheckoutStep("confirm")
        If tOrdine IsNot Nothing Then tOrdine.Visible = True
        ApplyCheckoutStepUi()
    ElseIf String.Equals(Request.QueryString("payguide"), "1", StringComparison.OrdinalIgnoreCase) AndAlso isLogged AndAlso Not Page.IsPostBack Then
        ' PAYPAL-FAILED-PAYMENT-GUIDE-1A: i pulsanti della guida aprono il passo di pagamento con una GET, come gli altri ritorni (nessun postback).
        SetCheckoutStep("checkout")
        If tOrdine IsNot Nothing Then tOrdine.Visible = True
        ApplyCheckoutStepUi()
    End If
    ShowCartPriceRevalidationMessage()
    ShowCartRecoveryMessage()
    ShowOrderInventoryAvailabilityMessage()
    ShowCheckoutFailureFromSession()
    StabilizeCartAddressEditUi()
    End Sub

    Private Sub ConfigureCartDataSources()
        IvaTipo = GetSessionInt("IvaTipo", 0)
        If IvaTipo = 1 Then
            Me.lblPrezzi.Text = "Prezzi IVA esclusa"
        ElseIf IvaTipo = 2 Then
            If SafeDbl(Session("Iva_Utente"), -1) > -1 Then
                Me.lblPrezzi.Text = "Prezzi IVA inclusa (IVA al " & Convert.ToString(Session("Iva_Utente")) & "%)"
            Else
                Me.lblPrezzi.Text = "Prezzi IVA inclusa"
            End If
        End If
    End Sub

    ' forgotten code?

    ' preleva_prezzi_articoli() hardening Session/parametri
    Sub preleva_prezzi_articoli()
    Dim owner As CartStorefrontOwnerScope = CartStorefrontOwnerContext.ResolveForMutation(HttpContext.Current)
    If owner Is Nothing Then Exit Sub
    Dim LoginId As Integer = owner.LoginId

    Dim ivaUtente As Double = SafeDbl(Session("Iva_Utente"), -1)
    Dim ivaRCUtente As Double = SafeDbl(Session("IvaReverseCharge_Utente"), -1)

    Dim listino As Integer = owner.Listino

    Dim params As New Dictionary(Of String, String)
    params.Add("@IvaUtente", ivaUtente.ToString(CultureInfo.InvariantCulture))
    params.Add("@IvaRCUtente", ivaRCUtente.ToString(CultureInfo.InvariantCulture))
    params.Add("@listino", listino.ToString())

    Dim loginOrSessionId As String = ""
    If LoginId = 0 Then
        loginOrSessionId = "COALESCE(LoginId,0)<=0 AND SessionID=@SessionId"
        params.Add("@SessionId", owner.SessionId)
    Else
        loginOrSessionId = "LoginId=@LoginId"
        params.Add("@LoginId", LoginId.ToString())
    End If

    Dim innerJoin As String =
        " INNER JOIN (" &
        "   SELECT carrello.id AS idCarrello, carrello.ArticoliId, vsuperarticoli.id, vsuperarticoli.Nlistino, vsuperarticoli.InOfferta, vsuperarticoli.DescrizioneIvaRC, " &
        "   IF((InOfferta=1) AND ((OfferteDataInizio<=CURDATE()) AND (OfferteDataFine>=CURDATE())),vsuperarticoli.PrezzoPromo,vsuperarticoli.Prezzo) AS new_Prezzo, " & _
        "   IF((InOfferta=1) AND ((OfferteDataInizio<=CURDATE()) AND (OfferteDataFine>=CURDATE())),IF(@IvaUtente>-1,((vsuperarticoli.PrezzoPromo)*((@IvaUtente/100)+1)),vsuperarticoli.PrezzoPromoIvato),IF(@IvaUtente>-1,((vsuperarticoli.Prezzo)*((@IvaUtente/100)+1)),vsuperarticoli.PrezzoIvato)) AS new_PrezzoIvato, " & _
        "   IF((InOfferta=1) AND ((OfferteDataInizio<=CURDATE()) AND (OfferteDataFine>=CURDATE())),IF(@IvaRCUtente>-1,((vsuperarticoli.PrezzoPromo)*((@IvaRCUtente/100)+1)),vsuperarticoli.PrezzoPromoIvato),IF(@IvaRCUtente>-1,((vsuperarticoli.Prezzo)*((@IvaRCUtente/100)+1)),-1)) AS new_PrezzoRC " & _
        "   FROM carrello INNER JOIN vsuperarticoli ON (carrello.ArticoliId=vsuperarticoli.id) " &
        "   WHERE (vsuperarticoli.Nlistino=@listino) AND " & loginOrSessionId &
        " ) AS t1 ON t1.idCarrello=carrello.id "

    ExecuteUpdate("carrello " & innerJoin,
                  "carrello.Prezzo=new_Prezzo, carrello.PrezzoIvato=new_PrezzoIvato, carrello.ValoreIvaRC=new_PrezzoRC, carrello.DescrizioneIvaRC=DescrizioneIvaRC",
                  "",
                  params)

    End Sub

	
    Protected Sub Page_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreRender
        ' One logical checkout key is protected by the rendered ViewState. Two
        ' concurrent postbacks from this page therefore claim the same DB row.
        EnsureCheckoutRequestId()
        EnsureCartUpdateRequestId()
        EnsureCheckoutSubmitCsrfToken()
        Me.Title = Me.Title & " - Il tuo Carrello"
		
        Dim LoginId As Integer = GetSessionInt("LoginId", 0)

		'cancella_campi_destinazione_alternativa_o_indirizzo_spedizione()
        ConfigureCartDataSources()

        'Nascondo i pannelli dei dati anagrafici quando non sono loggato
        If LoginId > 0 Then
            Me.pnlFatturazione.Visible = True
			Me.PnlSpedizione.Visible = True
			Me.PnlDestinazione.Visible = False
            Me.Panel_Note.Visible = True
        Else
            Me.pnlFatturazione.Visible = False
			Me.PnlSpedizione.Visible = False
            Me.PnlDestinazione.Visible = False
            Me.Panel_Note.Visible = False
        End If
        StabilizeCartAddressEditUi()
        RenderClearCartAction()
		
		
    End Sub

    Private Sub ClearCheckoutSubmitError()
        If pnlCheckoutSubmitError IsNot Nothing Then pnlCheckoutSubmitError.Visible = False
        If litCheckoutSubmitError IsNot Nothing Then litCheckoutSubmitError.Text = ""
    End Sub

    Private Sub ShowCheckoutSubmitError(ByVal message As String, Optional ByVal returnToConfirm As Boolean = True)
        Dim safeMessage As String = If(String.IsNullOrWhiteSpace(message), CheckoutTechnicalErrorMessage, message.Trim())
        If pnlCheckoutSubmitError IsNot Nothing Then pnlCheckoutSubmitError.Visible = True
        If litCheckoutSubmitError IsNot Nothing Then litCheckoutSubmitError.Text = HttpUtility.HtmlEncode(safeMessage)
        If returnToConfirm Then
            If tOrdine IsNot Nothing Then tOrdine.Visible = True
            SetCheckoutStep("confirm")
        End If
        ApplyCheckoutStepUi()

        Dim script As String =
            "(function(){" &
            "var s=document.getElementById('spinner_caricamento');if(s){s.style.display='none';}" &
            "var b=document.querySelector('[id$=""btInviaOrdine""]');if(b){b.style.display='';b.removeAttribute('aria-disabled');}" &
            "var e=document.getElementById('pnlCheckoutSubmitError');if(e){e.focus();}" &
            "})();"
        ScriptManager.RegisterStartupScript(Me, Me.GetType(), "checkoutSubmitFailure", script, True)
    End Sub

    Private Function CurrentCheckoutRequestId() As String
        Return Convert.ToString(ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture)
    End Function

    Private Sub DispatchCheckoutFailure(ByVal reason As CheckoutFailureReason,
                                        ByVal phase As String,
                                        Optional ByVal failure As Exception = Nothing)
        Dim failedRequestId As String = CurrentCheckoutRequestId()
        ' A redirect creates a fresh page/ViewState and therefore a fresh
        ' RequestId. Rotate this instance too so a failed dispatcher cannot
        ' accidentally render the retired key back to the browser.
        ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY) = OrderDurableIdempotencyService.CreateRequestId()
        CheckoutFailureRecoveryService.RetireAndDispatch(
            HttpContext.Current, failedRequestId, reason, phase, failure)
    End Sub

    Private Sub ShowCheckoutFailureFromSession()
        If Page.IsPostBack OrElse
           Not String.Equals(Request.QueryString(CheckoutFailureRecoveryService.FailureQueryName),
                             CheckoutFailureRecoveryService.FailureQueryValue,
                             StringComparison.Ordinal) Then Return

        Dim failure As CheckoutFailureFlash = Nothing
        If Not CheckoutFailureRecoveryService.TryConsumeFailure(HttpContext.Current, failure) OrElse
           failure Is Nothing Then Return

        ViewState(CHECKOUT_REQUEST_VIEWSTATE_KEY) = OrderDurableIdempotencyService.CreateRequestId()
        RestoreCheckoutDraftSelectionAfterPrg()
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, CurrentCheckoutRequestId(), "ConfirmGet", "recovered", Nothing,
            "not-claimed", "none", "ValidateDraft")

        Select Case failure.Reason
            Case CheckoutFailureReason.ShippingAddressInvalid,
                 CheckoutFailureReason.ShippingMethodMissing,
                 CheckoutFailureReason.CashOnDeliveryNotOffered,
                 CheckoutFailureReason.PaymentMethodMissing,
                 CheckoutFailureReason.PaymentMethodNotAllowed
                SetCheckoutStep("checkout")
                If tOrdine IsNot Nothing Then tOrdine.Visible = True
                ShowCheckoutSubmitError(failure.Message, False)
            Case CheckoutFailureReason.CartInvalid
                SetCheckoutStep("cart")
                ShowCheckoutSubmitError(failure.Message, False)
            Case Else
                SetCheckoutStep("confirm")
                If tOrdine IsNot Nothing Then tOrdine.Visible = True
                ShowCheckoutSubmitError(failure.Message)
        End Select
    End Sub

    Private Sub RestoreCheckoutDraftSelectionAfterPrg()
        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            Dim draft As CheckoutDraftState = Nothing
            If identity Is Nothing OrElse Not identity.IsComplete OrElse
               Not CheckoutDraftService.TryReadSelectionForRetry(HttpContext.Current, identity, draft) Then Return
            Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                connection.Open()
                If Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Return
                Dim address As CheckoutAddressSnapshot = Nothing
                If Not CheckoutAddressService.TryResolve(connection, Nothing, identity, draft.ShippingAddressId, address) Then
                    SetAddressSelectionMessage(InvalidShippingAddressMessage, True)
                    Return
                End If
            End Using
            SetCartShippingAddressId(draft.ShippingAddressId)
            SetCartShippingAddressIsManual(draft.ShippingAddressId > 0)
            If tbVettoriId IsNot Nothing Then tbVettoriId.Text = draft.DeliveryMethodId.ToString(CultureInfo.InvariantCulture)
            If tbPagamenti IsNot Nothing Then tbPagamenti.Text = draft.PaymentMethodId.ToString(CultureInfo.InvariantCulture)
            If cbAssicurazione IsNot Nothing Then cbAssicurazione.Checked = draft.InsuranceSelected
            If txtNoteSpedizione IsNot Nothing Then txtNoteSpedizione.Text = draft.Notes
            ApplyCurrentShippingAddress()
        Catch ex As Exception
            CheckoutFailureRecoveryService.TracePhase(
                HttpContext.Current, CurrentCheckoutRequestId(), "ValidateDraft", "recovery-failed", ex,
                "not-claimed", "none", "ConfirmGet")
        End Try
    End Sub

    Private Function TryGetCheckoutValidationFailure(ByRef reason As CheckoutFailureReason) As Boolean
        Page.Validate(CHECKOUT_SUBMIT_VALIDATION_GROUP)
        For Each validator As IValidator In Page.Validators
            Dim groupedValidator As BaseValidator = TryCast(validator, BaseValidator)
            If groupedValidator Is Nothing OrElse
               Not String.Equals(groupedValidator.ValidationGroup, CHECKOUT_SUBMIT_VALIDATION_GROUP, StringComparison.Ordinal) OrElse
               groupedValidator.IsValid Then Continue For

            Select Case groupedValidator.ID
                Case "cvCheckoutShippingAddress"
                    reason = CheckoutFailureReason.ShippingAddressInvalid
                Case "cvCheckoutShippingMethod"
                    reason = CheckoutFailureReason.ShippingMethodMissing
                Case "cvCheckoutPaymentMethod"
                    reason = CheckoutFailureReason.PaymentMethodMissing
                Case "cvCheckoutTerms"
                    reason = CheckoutFailureReason.TermsNotAccepted
                Case Else
                    reason = CheckoutFailureReason.CartInvalid
            End Select
            Return True
        Next
        Return False
    End Function

    Private Function HasInvalidCheckoutValidator() As Boolean
        If Page Is Nothing OrElse Page.Validators Is Nothing Then Return False
        Dim ignored As CheckoutFailureReason = CheckoutFailureReason.CartInvalid
        Return TryGetCheckoutValidationFailure(ignored)
    End Function

    Protected Sub cvCheckoutSubmit_ServerValidate(ByVal source As Object, ByVal args As ServerValidateEventArgs)
        Dim validator As CustomValidator = TryCast(source, CustomValidator)
        If validator Is Nothing Then
            args.IsValid = False
            Return
        End If

        Select Case validator.ID
            Case "cvCheckoutShippingAddress"
                args.IsValid = Not IsBlankLabel(lblTab_CapSpedizione) AndAlso
                    Not IsBlankLabel(lblTab_CittaSpedizione) AndAlso
                    Not IsBlankLabel(lblTab_ProvinciaSpedizione)
            Case "cvCheckoutShippingMethod"
                ' Early validation is structural; capture also requires this
                ' request's rebuilt choices and tenant-aware carrier validation.
                args.IsValid = tbVettoriId IsNot Nothing AndAlso SafeIntFromDb(tbVettoriId.Text, 0) <> 0
            Case "cvCheckoutPaymentMethod"
                args.IsValid = tbPagamenti IsNot Nothing AndAlso SafeIntFromDb(tbPagamenti.Text, 0) > 0
            Case "cvCheckoutTerms"
                args.IsValid = TermsConsentAccepted()
            Case Else
                args.IsValid = False
        End Select
    End Sub

    Private Sub LogCheckoutSubmitFailure(ByVal ex As Exception, ByVal phase As String)
        Try
            Dim effective As Exception = ex
            While effective IsNot Nothing AndAlso effective.InnerException IsNot Nothing
                effective = effective.InnerException
            End While
            Dim errorType As String = If(effective Is Nothing, "Exception", effective.GetType().Name)
            Dim safePhase As String = If(String.IsNullOrWhiteSpace(phase), "unknown", phase.Trim())
            KeepStoreLog.Error(
                "checkout-submit",
                "Checkout submit failed. phase=" & safePhase & "; errorType=" & errorType & ".",
                Nothing,
                HttpContext.Current)
        Catch
        End Try
    End Sub

    Protected Sub Repeater1_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles Repeater1.PreRender
        Dim i As Integer

        'Carrello Normale
        For i = 0 To Repeater1.items.Count - 1
            Dim img As Image
            Dim dispo As Label
            Dim arrivo As Label
            Dim importo As Label
            Dim importoIvato As Label
            Dim peso As Label
            Dim tbQta As TextBox

            tbQta = Repeater1.items(i).FindControl("tbQta")
            img = Repeater1.items(i).FindControl("imgDispo")
            dispo = Repeater1.items(i).FindControl("lblDispo")
            arrivo = Repeater1.items(i).FindControl("lblArrivo")
            importo = Repeater1.items(i).FindControl("lblImporto")
            importoIvato = Repeater1.items(i).FindControl("lblImportoIvato")
            peso = Repeater1.items(i).FindControl("lblPeso")

        Dim qtaRiga As Integer = SafeIntFromText(tbQta.Text, 0)
        qta = qta + qtaRiga

    If qtaRiga > 0 Then

    If IvaTipo = 1 Then
        importo.Visible = True
        importoIvato.Visible = False
        Repeater1.items(i).FindControl("lblprezzo").Visible = True
        Repeater1.items(i).FindControl("lblprezzoivato").Visible = False

        TotaleMerce += SafeDblFromText(importo.Text, 0)
    Else
        importo.Visible = False
        importoIvato.Visible = True
        Repeater1.items(i).FindControl("lblprezzo").Visible = False
        Repeater1.items(i).FindControl("lblprezzoivato").Visible = True

        TotaleMerce += SafeDblFromText(importoIvato.Text, 0)
    End If

    Session("TotaleMerce") = TotaleMerce

    If Not _shippingEligibilityRebuiltThisRequest Then
        imponibile = imponibile + SafeDblFromText(importo.Text, 0)
    End If
    calcolo_iva = calcolo_iva + (SafeDblFromText(importoIvato.Text, 0) - SafeDblFromText(importo.Text, 0))
    totale = totale + SafeDblFromText(importoIvato.Text, 0)

    If Not _shippingEligibilityRebuiltThisRequest AndAlso peso IsNot Nothing AndAlso peso.Text <> "" Then
        pesoTotale = pesoTotale + SafeDblFromText(peso.Text, 0)
    End If

    If DispoTipo = 1 Then
        Dim dispoDouble As Double = 0
        Dim dispoTxt As String = If(dispo.Text, "").Replace("âˆ’", "-").Replace(">", "").Trim()
        Double.TryParse(dispoTxt.Replace(",", "."), NumberStyles.Any, CultureInfo.InvariantCulture, dispoDouble)

        If dispoDouble > DispoMinima Then
            img.ImageUrl = "~/images/verde.gif"
            img.AlternateText = "Disponibile"
        ElseIf dispoDouble > 0 Then
            img.ImageUrl = "~/images/giallo.gif"
            img.AlternateText = "DisponibilitÃ  Scarsa"
        Else
            Dim arrivoDouble As Double = 0
            Double.TryParse(If(arrivo.Text, "0").Replace(",", "."), NumberStyles.Any, CultureInfo.InvariantCulture, arrivoDouble)

            If arrivoDouble > 0 Then
                img.ImageUrl = "~/images/azzurro.gif"
                img.AlternateText = "In Arrivo"
            Else
                img.ImageUrl = "~/images/rosso.gif"
                img.AlternateText = "Non Disponibile"
            End If
        End If

    ElseIf DispoTipo = 2 Then
        img.Visible = False
    End If
    End If
        Next

        ' ------------------------ CONTEGGIO DEI TOTALI DA PAGARE -----------------------
        'Salvataggio per l'SQLData relativo ai vettori in PROMO
        Session.Item("Imponibile") = imponibile - imponibile_gratis

        Me.lblImponibile.Text = FormatCurrencyIt(imponibile)
        Me.lblCartSubtotalOnly.Text = FormatCurrencyIt(TotaleMerce)
        'Session("Calcolo_Iva") = calcolo_iva
        Me.tbPeso.Text = pesoTotale

        Me.tbTotale.Text = totale
        ' --------------------------------------------------------------------------------

        'ABILITA E DISABILITA I PULSANTI
        ArticoliCarrello(qta)
        ApplyRepeaterItemLock(Repeater1, Not IsAddressEditModeActive())

        'Me.gvVettori.DataBind()
    End Sub

    Public Sub ArticoliCarrello(ByVal numero As Integer)
        Me.lblArticoli.Text = numero
        Dim hasItems As Boolean = (numero > 0)
        _cartHasItems = hasItems
        If lblArticoli IsNot Nothing Then lblArticoli.Visible = hasItems
        If lblPresenti IsNot Nothing Then lblPresenti.Visible = hasItems
        If lblPrezzi IsNot Nothing Then lblPrezzi.Visible = hasItems
        If CartItemsWrap IsNot Nothing Then CartItemsWrap.Visible = hasItems
        If CartEmptyPanel IsNot Nothing Then CartEmptyPanel.Visible = Not hasItems
        If CartActionsWrap IsNot Nothing Then CartActionsWrap.Visible = hasItems
        If CartSummaryColumn IsNot Nothing AndAlso Not hasItems Then CartSummaryColumn.Visible = False
        If Not hasItems Then
            SetCheckoutStep("cart")
            If tOrdine IsNot Nothing Then tOrdine.Visible = False
            If pnlCheckoutConfirm IsNot Nothing Then pnlCheckoutConfirm.Visible = False
        End If
        If pnlLoginRequired IsNot Nothing AndAlso Not hasItems Then pnlLoginRequired.Visible = False
        If numero = 0 Then
            Me.lblPresenti.Text = "articoli nel carrello"
            Me.btSvuota.Visible = False
            Me.btCompleta.Visible = False
            Me.btAggiorna.Visible = True
        ElseIf numero = 1 Then
            Me.lblPresenti.Text = "articolo nel carrello"
            Me.btSvuota.Visible = True
            If (Me.gvVettoriPromo.Visible = True) Then
                Me.btCompleta.Visible = False
            Else
                Me.btCompleta.Visible = True
            End If
            Me.btAggiorna.Visible = True
        Else
            Me.lblPresenti.Text = "articoli nel carrello"
            Me.btSvuota.Visible = True
            If (Me.gvVettoriPromo.Visible = True) Then
                Me.btCompleta.Visible = False
            Else
                Me.btCompleta.Visible = True
            End If
            Me.btAggiorna.Visible = True
        End If
		if Me.Session("CanOrder") = 0 Then
			Me.btCompleta.Visible = False
			Me.canorder.Visible = True
		else
			Me.canorder.Visible = False
		End If
        ApplyCartReadAvailabilityUi()
    End Sub

    ' SITE-BANNER-CART-1A (progetto BANNER-UNICO-1A): messaggio di servizio del carrello (posizione 6), solo al primo passo, anche a
    ' carrello vuoto; mai in spedizione e pagamento, riepilogo e carrello non consultabile. Si legge per ultimo, in fondo a
    ' Page_PreRenderComplete, quando passo e stato del carrello sono definitivi. Un errore resta nel registro (solo il tipo) e il
    ' cliente vede il carrello senza banner.
    Private Sub BindCartBanner()
        litCartBanner.Text = String.Empty
        phCartBanner.Visible = False
        If _cartReadUnavailable OrElse IsCheckoutStepVisible() Then Return
        If Response.IsRequestBeingRedirected OrElse Response.StatusCode <> 200 Then Return
        Dim companyId As Integer = GetSessionInt("AziendaID", 0)
        If companyId <= 0 Then Return
        Try
            Dim html As String
            Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                html = StorefrontCartBanner.ReadHtml(connection, companyId, AddressOf IsCartBannerOwnHost)
            End Using
            If String.IsNullOrEmpty(html) Then Return
            litCartBanner.Text = html
            phCartBanner.Visible = True
        Catch ex As Exception
            Try
                Dim errorType As String = ex.GetType().Name
                Dim mysqlError As MySqlException = TryCast(ex, MySqlException)
                If mysqlError IsNot Nothing Then errorType &= "; number=" & mysqlError.Number.ToString(CultureInfo.InvariantCulture)
                KeepStoreLog.Error("cart-banner", "Cart banner read failed. errorType=" & errorType & ".", Nothing, HttpContext.Current)
            Catch
            End Try
        End Try
    End Sub

    Private Shared Function IsCartBannerOwnHost(ByVal host As String) As Boolean
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(HttpContext.Current)
        Return tenant IsNot Nothing AndAlso StorefrontCanonicalHostPolicy.IsRequestHostAllowed(tenant, host, False)
    End Function

    Private Sub ApplyCartReadAvailabilityUi()
        Dim cartRead As CartAuthoritativeReadModel = CartAuthoritativeReadModel.GetCurrent(HttpContext.Current)
        Dim readUnavailable As Boolean = cartRead Is Nothing OrElse Not cartRead.HasOwner OrElse Not cartRead.LoadSucceeded
        _cartReadUnavailable = readUnavailable
        If CartReadUnavailablePanel IsNot Nothing Then CartReadUnavailablePanel.Visible = readUnavailable
        If Not readUnavailable Then Return

        ' Restored controls are not proof of a successful authoritative read.
        ' Presentation only: preserve cart rows, quantities and checkout Session.
        For Each control As Control In New Control() {
            CartEmptyPanel, CartItemsWrap, CartActionsWrap, CartSummaryColumn,
            Panel_Unico, tOrdine, pnlCheckoutConfirm, pnlLoginRequired,
            lblArticoli, lblPresenti, lblPrezzi, canorder,
            btCompleta, btnVaiConfermaOrdine, btInviaOrdine, btSalvaPreventivo}
            If control IsNot Nothing Then control.Visible = False
        Next
        ConfigureCheckoutStepLink(lnkCheckoutStep1, 1, True, False)
        ConfigureCheckoutStepLink(lnkCheckoutStep2, 2, False, False)
        ConfigureCheckoutStepLink(lnkCheckoutStep3, 3, False, False)
    End Sub

    Private Sub SendOrder()

        Try
            If Not ValidateOrderNotesLength() Then Return
            ' La conferma che il cliente ha davanti: la bozza in sessione, solo se e quella mostrata da questa pagina
            ' (un'altra scheda o un invio precedente possono averla sostituita). Letta prima della nuova sigillatura.
            Dim shownDraft As CheckoutDraftState = Nothing
            Dim shownKey As String = CapturePostedShownDraftKey()
            Dim shownIdentity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            Dim shownIsCurrent As Boolean =
                shownKey <> "" AndAlso shownIdentity IsNot Nothing AndAlso shownIdentity.IsComplete AndAlso
                CheckoutDraftService.TryReadSelectionForRetry(HttpContext.Current, shownIdentity, shownDraft) AndAlso
                String.Equals(shownDraft.Fingerprint, shownKey, StringComparison.Ordinal)
            Dim currentDeliveryId As Integer
            If Not TryRebuildAndValidateCurrentDeliverySelection(True, currentDeliveryId) Then
                ShowCurrentShippingSelectionFailure()
                Return
            End If
            LeggiPagamenti()
            StoreCheckoutOrderSession(4, "Ordine")
            Dim draft As CheckoutDraftState = Nothing
            Dim draftFailure As CheckoutFailureReason = CheckoutFailureReason.CartInvalid
            If Not TryCaptureAuthoritativeCheckoutDraft(4, draft, draftFailure) Then
                DispatchCheckoutFailure(draftFailure, "ValidateDraft")
                Return
            End If
            ' Un ordine non parte con condizioni diverse da quelle della conferma mostrata: se qualcosa e cambiato
            ' (o la conferma mostrata non e piu quella corrente) il cliente rivede la conferma aggiornata e invia di nuovo.
            If Not shownIsCurrent OrElse Not HasSameCheckoutConditions(shownDraft, draft) Then
                If chkTermsConsent IsNot Nothing Then chkTermsConsent.Checked = False
                ShowCheckoutSubmitError(CheckoutConditionsChangedMessage, True)
                Return
            End If
            RedirectToOrdineWithQuery("C=" & HttpUtility.UrlEncode(Cookie.ToUpper()))

        Catch ex As Exception
            LogCheckoutSubmitFailure(ex, "order-token")
            DispatchCheckoutFailure(CheckoutFailureReason.TechnicalTransient, "order-token", ex)
        End Try

    End Sub

    Protected Sub gvVettori_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles gvVettori.PreRender
        If _shippingRebuildAttemptedThisRequest Then Return
        RestoreCheckoutOptionSelections()
        LeggiVettori()
    End Sub

    Private Sub RestoreCheckoutOptionSelections()
        If _shippingRebuildAttemptedThisRequest Then Return
        Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
        Dim draft As CheckoutDraftState = Nothing
        If identity Is Nothing OrElse Not identity.IsComplete OrElse
           Not CheckoutDraftService.TryReadSelectionForRetry(HttpContext.Current, identity, draft) Then Return
        ' Le scelte della bozza si rimettono solo quando il browser non ha mandato le proprie (pagina aperta o ricaricata,
        ' ritorno dalla conferma dove le opzioni sono nascoste). Se il gruppo arriva dal browser porta la scelta del cliente,
        ' oppure il ripristino gia fatto nella risposta precedente: sovrascriverlo impedirebbe di cambiare vettore o pagamento.
        If Not IsCheckoutOptionGroupPosted("spedizione") Then
            RestoreGridRadioSelection(gvVettori, "rbSpedizione", draft.DeliveryMethodId)
            RestoreGridRadioSelection(gvVettoriPromo, "rbSpedizione", draft.DeliveryMethodId)
        End If
        If Not IsCheckoutOptionGroupPosted("pagamento") Then
            RestoreGridRadioSelection(gvPagamento, "rbPagamento", draft.PaymentMethodId)
        End If
    End Sub

    ' Vero se nella richiesta il browser ha mandato una scelta per quel gruppo di opzioni (nome del gruppo dei radio).
    Private Function IsCheckoutOptionGroupPosted(ByVal groupName As String) As Boolean
        If Not Page.IsPostBack OrElse Request Is Nothing Then Return False
        Return Not String.IsNullOrEmpty(Request.Form(groupName))
    End Function

    Private Sub RestoreGridRadioSelection(ByVal grid As GridView,
                                          ByVal radioId As String,
                                          ByVal selectedId As Integer)
        If grid Is Nothing OrElse selectedId = 0 Then Return
        For Each row As GridViewRow In grid.Rows
            If row.RowType <> DataControlRowType.DataRow Then Continue For
            Dim idLabel As Label = TryCast(row.FindControl("lblId"), Label)
            Dim radio As Control = row.FindControl(radioId)
            If radio Is Nothing OrElse idLabel Is Nothing Then Continue For
            RbSetChecked(radio, SafeIntFromDb(idLabel.Text, 0) = selectedId AndAlso RbGetEnabled(radio))
        Next
    End Sub

    Public Sub LeggiVettori(Optional ByVal allowAutomaticSelection As Boolean = True)

    Dim i As Integer
    Dim rb As Control
    Dim lbl As Label
    Dim lblCosto As Label
    Dim sel As Boolean = False

    ' Resetto il prezzo relativo al metodo di pagamento
    lblPagamento.Text = FormatCurrencyIt(0D)

    ' Base imponibile (la Label contiene spesso il simbolo euro, quindi la leggo in modo safe)
    Dim imponibileBase As Double = SafeMoney(Me.lblImponibile.Text, 0)

    'Controllo se Esiste ed Ã¨ abilitato un Vettore PROMO
    Dim Vettore_Promo_Abilitato As Integer = 0
    For i = 0 To (Me.gvVettoriPromo.Rows.Count - 1)
        rb = TryCast(gvVettoriPromo.Rows(i).FindControl("rbSpedizione"), Control)
        If rb IsNot Nothing AndAlso RbGetEnabled(rb) = True Then
            Vettore_Promo_Abilitato = 1
            Exit For
        End If
    Next

    'Controllo se Ã¨ selezionato un vettore NORMALE
    Dim Vettore_NoNPromo_Selezionato As Integer = 0
    For i = 0 To (Me.gvVettori.Rows.Count - 1)
        rb = TryCast(gvVettori.Rows(i).FindControl("rbSpedizione"), Control)
        If rb IsNot Nothing AndAlso RbGetChecked(rb) = True Then
            Vettore_NoNPromo_Selezionato = 1
            Exit For
        End If
    Next

    If (Vettore_Promo_Abilitato = 0) Or ((Vettore_Promo_Abilitato = 1) And (Vettore_NoNPromo_Selezionato = 1)) Then

        For i = 0 To gvVettori.Rows.Count - 1

            rb = TryCast(gvVettori.Rows(i).FindControl("rbSpedizione"), Control)
            If rb IsNot Nothing AndAlso RbGetChecked(rb) Then

                sel = True

                'Spedizione
                lblCosto = TryCast(gvVettori.Rows(i).FindControl("lblCosto"), Label)
                Dim costoSped As Double = SafeMoney(If(lblCosto IsNot Nothing, lblCosto.Text, "0"), 0)
                Me.lblSpeseSped.Text = FormatCurrencyIt(costoSped)

                lbl = TryCast(gvVettori.Rows(i).FindControl("lblId"), Label)
                If lbl IsNot Nothing Then Me.tbVettoriId.Text = lbl.Text

                'Assicurazione e contrassegno: numeri del database (chiavi della griglia), mai testo
                Dim charges As CarrierCharges
                Dim insuranceAvailable As Boolean = ApplyCarrierCharges(TryReadGridCarrierCharges(gvVettori, i, charges), charges)

                AggiornaSpeseAssicurazione()

                If Not insuranceAvailable Then
                    Me.cbAssicurazione.Checked = False
                    Me.cbAssicurazione.Enabled = False
                Else
                    Me.cbAssicurazione.Enabled = True
                End If

            End If
        Next

        If sel = False AndAlso allowAutomaticSelection Then
            If (gvVettori.Rows.Count > 0) And (Selezionato_Vettore_Promo = 0) Then
                rb = TryCast(gvVettori.Rows(0).FindControl("rbSpedizione"), Control)
                If rb IsNot Nothing Then
                    RbSetChecked(rb, True)
                    LeggiVettori(allowAutomaticSelection)
                    Exit Sub
                End If
            End If
        End If

    Else

        For i = 0 To Me.gvVettoriPromo.Rows.Count - 1

            rb = TryCast(gvVettoriPromo.Rows(i).FindControl("rbSpedizione"), Control)

            If allowAutomaticSelection AndAlso rb IsNot Nothing AndAlso RbGetEnabled(rb) = True Then
                RbSetChecked(rb, True)
            End If

            If rb IsNot Nothing AndAlso RbGetChecked(rb) Then

                sel = True

                'Spedizione
                lblCosto = TryCast(gvVettoriPromo.Rows(i).FindControl("lblCosto"), Label)
                Dim costoSped As Double = SafeMoney(If(lblCosto IsNot Nothing, lblCosto.Text, "0"), 0)
                Me.lblSpeseSped.Text = FormatCurrencyIt(costoSped)

                lbl = TryCast(gvVettoriPromo.Rows(i).FindControl("lblId"), Label)
                If lbl IsNot Nothing Then Me.tbVettoriId.Text = lbl.Text

                'Assicurazione e contrassegno: numeri del database (chiavi della griglia), mai testo
                Dim charges As CarrierCharges
                Dim insuranceAvailable As Boolean = ApplyCarrierCharges(TryReadGridCarrierCharges(gvVettoriPromo, i, charges), charges)

                AggiornaSpeseAssicurazione()

                If Not insuranceAvailable Then
                    Me.cbAssicurazione.Checked = False
                    Me.cbAssicurazione.Enabled = False
                Else
                    Me.cbAssicurazione.Enabled = True
                End If

            End If
        Next

    End If

    'Setto l'iva relativa al vettore selezionato
    If tbVettoriId.Text <> "" Then
        Session("Iva_Vettori") = IvaVettore(SafeIntFromText(tbVettoriId.Text, 0))
    End If

End Sub

    Public Sub AggiornaSpeseAssicurazione()
        If Me.cbAssicurazione.Checked Then
            Me.lblSpeseAss.Text = Me.lblAssicurazione.Text
        Else
            Me.lblSpeseAss.Text = FormatCurrencyIt(0D)
        End If
    End Sub

    Protected Sub gvPagamento_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles gvPagamento.PreRender
        RestoreCheckoutOptionSelections()
        LeggiPagamenti()
    End Sub

    Protected Sub gvPagamento_RowDataBound(ByVal sender As Object,
                                           ByVal e As GridViewRowEventArgs) Handles gvPagamento.RowDataBound
        If e Is Nothing OrElse e.Row Is Nothing OrElse e.Row.RowType <> DataControlRowType.DataRow Then Return
        If SafeIntFromDb(DataBinder.Eval(e.Row.DataItem, "OnLine"), 0) <> PayPalPaymentState.PAYPAL_ONLINE_VALUE Then Return

        Dim allowed As Boolean = False
        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            Dim paymentId As Integer = SafeIntFromDb(DataBinder.Eval(e.Row.DataItem, "id"), 0)
            If identity IsNot Nothing AndAlso identity.IsComplete AndAlso paymentId > 0 Then
                Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(identity.CompanyId, paymentId)
                allowed = cfg IsNot Nothing AndAlso PayPalCheckoutSafetyPolicy.CanUseLiveCheckout(HttpContext.Current, cfg)
            End If
        Catch
            allowed = False
        End Try

        If allowed Then Return
        Dim radio As Control = e.Row.FindControl("rbPagamento")
        If radio IsNot Nothing Then
            RbSetChecked(radio, False)
            RbSetEnabled(radio, False)
        End If
        e.Row.Visible = False
    End Sub

    Public Sub LeggiPagamenti()

    Dim i As Integer
    Dim rb As Control
    Dim Percentuale As Double
    Dim Fisso As Double
    Dim Minimo As Double
    Dim totPagamento As Double
    Dim lbl As Label
    Dim lblContrassegno As Label
    Dim sel As Boolean = False
    Dim firstSelectableIndex As Integer = -1

    ' Leggo importi in modo safe (le Label contengono spesso il simbolo euro)
    Dim impD As Double = SafeMoney(Me.lblImponibile.Text, 0)
    Dim spedD As Double = SafeMoney(Me.lblSpeseSped.Text, 0)
    Dim assD As Double = SafeMoney(Me.lblSpeseAss.Text, 0)

    ' Base su cui il costo del pagamento e percentuale: merce + spedizione + assicurazione + IVA, tutti dal
    ' database (Carrello_Totali senza costo di pagamento, buono e arrotondamento: come la base precedente).
    Dim baseTotals As CartTotalsResult = Nothing
    Dim totBase As Double = impD + spedD + assD
    Select Case TryReadDbTotals(False, False, False, baseTotals)
        Case CartTotalsOutcome.Ok
            totBase = CDbl(baseTotals.Merce) + spedD + assD + CDbl(baseTotals.Iva)
        Case CartTotalsOutcome.Unavailable
            _cartTotalsUnavailable = True
    End Select

    For i = 0 To gvPagamento.Rows.Count - 1

        rb = TryCast(gvPagamento.Rows(i).FindControl("rbPagamento"), Control)

        lblContrassegno = TryCast(gvPagamento.Rows(i).FindControl("lblContrassegno"), Label)

        If lblContrassegno IsNot Nothing AndAlso Val(lblContrassegno.Text) = 1 Then

            ' Spese del contrassegno del vettore scelto in questa richiesta; non note = contrassegno non selezionabile.
            If _carrierCodKnown Then
                Percentuale = CDbl(_carrierCodPercent)
                Fisso = CDbl(_carrierCodFixed)
                Minimo = CDbl(_carrierCodMinimum)
            Else
                Percentuale = 0
                Fisso = 0
                Minimo = 0
            End If

            If RitiroSede = True OrElse Not _carrierCodKnown Then
                If rb IsNot Nothing Then
                    RbSetChecked(rb, False)
                    RbSetEnabled(rb, False)
                End If
            Else
                If rb IsNot Nothing Then RbSetEnabled(rb, True)
            End If

        Else

            lbl = TryCast(gvPagamento.Rows(i).FindControl("lblCostoP"), Label)
            Percentuale = SafeDblFromText(If(lbl IsNot Nothing, lbl.Text, "0"), 0)

            lbl = TryCast(gvPagamento.Rows(i).FindControl("lblCostoF"), Label)
            Fisso = SafeMoney(If(lbl IsNot Nothing, lbl.Text, "0"), 0)

            Minimo = 0

        End If

        ' CHECKOUT-PAYMENT-FALLBACK-ORDER-1A: il candidato della scelta automatica si valuta sullo stato FINALE della riga,
        ' cioe dopo l'eventuale disattivazione del contrassegno (prima si valutava lo stato d'ingresso).
        If firstSelectableIndex = -1 AndAlso rb IsNot Nothing AndAlso RbGetEnabled(rb) Then
            firstSelectableIndex = i
        End If

        totPagamento = (totBase * (Percentuale / 100)) + Fisso
        If totPagamento < Minimo Then
            totPagamento = Minimo
        End If

        lbl = TryCast(gvPagamento.Rows(i).FindControl("lblCosto"), Label)
        Try
            If lbl IsNot Nothing Then lbl.Text = FormatCurrencyIt(totPagamento)
        Catch
            If lbl IsNot Nothing Then lbl.Text = FormatCurrencyIt(0D)
        End Try

        If rb IsNot Nothing AndAlso RbGetChecked(rb) = True AndAlso RbGetEnabled(rb) = True Then
            sel = True

            lbl = TryCast(gvPagamento.Rows(i).FindControl("lblId"), Label)
            If lbl IsNot Nothing Then Me.tbPagamenti.Text = lbl.Text

            lbl = TryCast(gvPagamento.Rows(i).FindControl("lblShopLogin"), Label)
            If lbl IsNot Nothing Then Me.tbShopIdGestPay.Text = lbl.Text

            Me.lblPagamento.Text = FormatCurrencyIt(totPagamento)
        End If

    Next

    If sel = False AndAlso firstSelectableIndex > -1 Then

        rb = TryCast(gvPagamento.Rows(firstSelectableIndex).FindControl("rbPagamento"), Control)
        If rb IsNot Nothing Then RbSetChecked(rb, True)

        lbl = TryCast(gvPagamento.Rows(firstSelectableIndex).FindControl("lblId"), Label)
        If lbl IsNot Nothing Then Me.tbPagamenti.Text = lbl.Text

        lbl = TryCast(gvPagamento.Rows(firstSelectableIndex).FindControl("lblShopLogin"), Label)
        If lbl IsNot Nothing Then Me.tbShopIdGestPay.Text = lbl.Text

        lbl = TryCast(gvPagamento.Rows(firstSelectableIndex).FindControl("lblCosto"), Label)
        If lbl IsNot Nothing Then
            Me.lblPagamento.Text = lbl.Text
        Else
            Me.lblPagamento.Text = FormatCurrencyIt(0D)
        End If

    ElseIf sel = False AndAlso gvPagamento.Rows.Count > 0 Then

        ' Nessuna delle righe mostrate e disponibile: nessun pagamento scelto. Prima restavano l'id e il costo vecchi e
        ' l'ordine poteva partire con un pagamento che il vettore non offre. Il controllo prima della conferma
        ' ("Seleziona un metodo di pagamento") e quello autorevole (id non valido) fermano conferma e invio.
        Me.tbPagamenti.Text = String.Empty
        Me.tbShopIdGestPay.Text = String.Empty
        Me.lblPagamento.Text = FormatCurrencyIt(0D)

    End If

    ' IVA e totale mostrati: dal database con il costo di pagamento scelto, il buono e l'arrotondamento.
    ApplyDbTotalsToLabels()

End Sub


    Protected Sub gvVettoriPromo_RowDataBound(ByVal sender As Object, ByVal e As GridViewRowEventArgs) Handles gvVettoriPromo.RowDataBound
        cont_indice_riga += 1
        If e.Row.RowType <> DataControlRowType.DataRow Then Return
        Dim selection As Control = e.Row.FindControl("rbSpedizione")
        RbSetEnabled(selection, False)
        RbSetChecked(selection, False)
        Dim data As DataRowView = TryCast(e.Row.DataItem, DataRowView)
        Dim snapshot As CurrentCartShippingSnapshot = Nothing
        If data Is Nothing OrElse Not TryGetCurrentShippingSnapshot(snapshot) Then Return
        Dim row As DataRow = data.Row
        Dim deliveryId As Decimal
        Dim managedThreshold As Decimal = 0D
        Dim maxWeight As Decimal
        Dim percent As Decimal
        If Not TryReadShippingColumn(row, "id", deliveryId) OrElse deliveryId = 0D OrElse
           Not row.Table.Columns.Contains("CostoMinimo") OrElse
           Not TryReadShippingColumn(row, "PesoMax", maxWeight) OrElse
           Not TryReadShippingColumn(row, "Costo_Percentuale", percent) Then Return
        If Not row.IsNull("CostoMinimo") AndAlso
           Not TryReadShippingColumn(row, "CostoMinimo", managedThreshold) Then Return
        TrackFreeShippingGoal(row, snapshot)
        Dim thresholdEligible As Boolean
        If managedThreshold > 0D Then
            Dim threshold As Decimal = RoundShippingMoney(managedThreshold)
            thresholdEligible = threshold > 0D AndAlso snapshot.QualifyingGross >= threshold
        Else
            Dim legacyThreshold As Decimal
            If Not TryReadShippingColumn(row, "Soglia_Minima", legacyThreshold) Then Return
            thresholdEligible = legacyThreshold <= snapshot.QualifyingNet
        End If
        If Not thresholdEligible OrElse maxWeight < snapshot.TotalWeight Then Return
        Dim cost As Label = TryCast(e.Row.FindControl("lblCosto"), Label)
        ' Preserve the existing percentage-cost base: qualifying merchandise net.
        If percent > 0D AndAlso cost IsNot Nothing Then
            cost.Text = FormatCurrencyIt(CDbl((snapshot.QualifyingNet / 100D) * percent))
        End If
        Dim costValue As Double = SafeMoney(If(cost IsNot Nothing, cost.Text, "0"), 0)
        If indice_riga_da_selezionare < 0 OrElse costValue < costo_promo_minimo Then
            costo_promo_minimo = costValue
            indice_riga_da_selezionare = cont_indice_riga
        End If
    End Sub


    Public Sub BindLstDestinazioneLstScegliIndirizzo
        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            If identity Is Nothing OrElse Not identity.IsComplete Then Throw New InvalidOperationException("Checkout owner is not available.")
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then
                    Throw New InvalidOperationException("Checkout owner is not valid.")
                End If
                Dim table As DataTable = CheckoutAddressService.LoadAlternativeAddresses(conn, Nothing, identity)
                table.Columns.Add("CAMPO", GetType(String))
                For Each row As DataRow In table.Rows
                    row("CAMPO") = String.Join(" ", New String() {
                        DbText(row("RagioneSocialeA")), "-", DbText(row("NomeA")), "-",
                        DbText(row("IndirizzoA")) & ", CAP: " & DbText(row("CapA")), "-",
                        DbText(row("CittaA")) & " (" & DbText(row("ProvinciaA")) & ")"})
                Next

                LstDestinazione.Items.Clear()
                LstDestinazione.DataSource = table
                LstDestinazione.DataValueField = "ID"
                LstDestinazione.DataTextField = "CAMPO"
                LstDestinazione.DataBind()
                LstDestinazione.Items.Insert(0, New ListItem("(Seleziona)", "0"))

                LstScegliIndirizzo.Items.Clear()
                LstScegliIndirizzo.DataSource = table
                LstScegliIndirizzo.DataValueField = "ID"
                LstScegliIndirizzo.DataTextField = "CAMPO"
                LstScegliIndirizzo.DataBind()
                LstScegliIndirizzo.Items.Insert(0, New ListItem("Indirizzo principale", "0"))
                ApplyCurrentShippingAddress()
            End Using
        Catch ex As Exception
            LogEx(ex, "BindLstDestinazioneLstScegliIndirizzo")
            If LstDestinazione IsNot Nothing Then LstDestinazione.Items.Clear()
            If LstScegliIndirizzo IsNot Nothing Then
                LstScegliIndirizzo.Items.Clear()
                LstScegliIndirizzo.Items.Insert(0, New ListItem("Indirizzo principale", "0"))
            End If
        End Try
    End Sub

    Public Function getIndirizzoPrincipale() As String

        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dsData As New DataSet

        Try
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text
			cmd.Parameters.AddWithValue("@id", GetUtentiIdSafe(0))
            cmd.CommandText = "SELECT CONCAT(RAGIONESOCIALE, ' - ', COGNOMENOME, ' - ',INDIRIZZO, ', CAP: ', CAP, ' - ',CITTA,' (', PROVINCIA, ')')AS CAMPO FROM utenti where ID = @id"

            Dim obj = cmd.ExecuteScalar()
            If obj IsNot Nothing AndAlso obj IsNot DBNull.Value Then
            Return obj.ToString()
            End If
            Return ""


            cmd.Dispose()

        Catch ex As Exception
        LogEx(ex, "SendOrder")

            Return "ERRORE"

        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try

    End Function

    Private Function ShippingAddressBelongsToCurrentUser(ByVal addressId As Integer) As Boolean
        If addressId <= 0 Then Return False

        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            If identity Is Nothing OrElse Not identity.IsComplete Then Return False
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then Return False
                Dim snapshot As CheckoutAddressSnapshot = Nothing
                Return CheckoutAddressService.TryResolve(conn, Nothing, identity, addressId, snapshot)
            End Using
        Catch ex As Exception
            LogEx(ex, "ShippingAddressBelongsToCurrentUser")
            Return False
        End Try
    End Function

    Private Sub SelectShippingAddressListValue(ByVal addressId As Integer)
        If LstScegliIndirizzo Is Nothing OrElse LstScegliIndirizzo.Items.Count = 0 Then Return

        Dim value As String = addressId.ToString()
        If LstScegliIndirizzo.Items.FindByValue(value) IsNot Nothing Then
            LstScegliIndirizzo.ClearSelection()
            LstScegliIndirizzo.SelectedValue = value
        End If
    End Sub

    Private Sub ClearShippingAddressSummary()
        lblTab_RagioneSocialeSpedizione.Text = ""
        lblTab_NomeSpedizione.Text = ""
        lblTab_IndirizzoSpedizione.Text = ""
        lblTab_CittaSpedizione.Text = ""
        lblTab_CapSpedizione.Text = ""
        lblTab_ProvinciaSpedizione.Text = ""
        lblTab_ZonaSpedizione.Text = ""
        lblTab_TelSpedizione.Text = ""
        lblTab_NotaDestinazione.Text = ""
    End Sub

    Private Sub FillMainShippingAddressSummary()
        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            If identity Is Nothing OrElse Not identity.IsComplete Then
                ClearShippingAddressSummary()
                Return
            End If
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then Throw New InvalidOperationException("Checkout owner is not valid.")
                Dim address As CheckoutAddressSnapshot = Nothing
                If CheckoutAddressService.TryResolve(conn, Nothing, identity, 0, address) Then
                    ApplyShippingAddressSnapshot(address)
                Else
                    ClearShippingAddressSummary()
                End If
            End Using
        Catch ex As Exception
            LogEx(ex, "FillMainShippingAddressSummary")
            ClearShippingAddressSummary()
        End Try
    End Sub

    Private Sub ApplyShippingAddressSnapshot(ByVal address As CheckoutAddressSnapshot)
        If address Is Nothing OrElse Not address.IsComplete Then
            ClearShippingAddressSummary()
            Return
        End If
        lblTab_RagioneSocialeSpedizione.Text = address.CompanyName
        lblTab_NomeSpedizione.Text = address.ContactName
        lblTab_IndirizzoSpedizione.Text = address.AddressLine
        lblTab_CapSpedizione.Text = address.PostalCode
        lblTab_CittaSpedizione.Text = address.City
        lblTab_ProvinciaSpedizione.Text = address.Province
        lblTab_ZonaSpedizione.Text = address.Zone
        lblTab_TelSpedizione.Text = address.Phone
        lblTab_NotaDestinazione.Text = address.Notes
    End Sub

    Private Sub ApplyAlternativeShippingAddress(ByVal addressId As Integer, ByVal isManual As Boolean)
        Dim address As CheckoutAddressSnapshot = Nothing
        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            If identity Is Nothing OrElse Not identity.IsComplete Then Throw New InvalidOperationException("Checkout owner is not available.")
            Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                connection.Open()
                If Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) OrElse
                   Not CheckoutAddressService.TryResolve(connection, Nothing, identity, addressId, address) Then
                    ApplyDefaultShippingAddress()
                    Return
                End If
            End Using
        Catch ex As Exception
            LogEx(ex, "ApplyAlternativeShippingAddress")
            ApplyDefaultShippingAddress()
            Return
        End Try

        SetCartShippingAddressId(addressId)
        SetCartShippingAddressIsManual(isManual)
        SelectShippingAddressListValue(addressId)
        ApplyShippingAddressSnapshot(address)
        If isManual Then
            SetShippingAddressUxState("Selezionato per questo ordine", "Stai usando un indirizzo scelto manualmente per il checkout corrente.")
        Else
            SetShippingAddressUxState("Predefinito", "Indirizzo consigliato: predefinito salvato nella tua area account.")
        End If
    End Sub

    Private Sub ApplyMainShippingAddress(ByVal isManual As Boolean)
        SetCartShippingAddressId(0)
        SetCartShippingAddressIsManual(isManual)
        SelectShippingAddressListValue(0)
        FillMainShippingAddressSummary()
        If isManual Then
            SetShippingAddressUxState("Selezionato per questo ordine", "Stai usando l'indirizzo principale per il checkout corrente.")
        Else
            SetShippingAddressUxState("Indirizzo principale", "Non risulta una sede alternativa predefinita: useremo l'indirizzo principale.")
        End If
    End Sub

    Private Sub ApplyDefaultShippingAddress()
        Dim prefId As Integer = calcola_indirizzo_spedizione_predefinito()
        If prefId > 0 AndAlso ShippingAddressBelongsToCurrentUser(prefId) Then
            ApplyAlternativeShippingAddress(prefId, False)
        Else
            ApplyMainShippingAddress(False)
        End If
    End Sub

    Private Sub ApplyCurrentShippingAddress()
        If GetCartShippingAddressIsManual() Then
            Dim selectedId As Integer = GetCartShippingAddressId()
            If selectedId > 0 Then
                If ShippingAddressBelongsToCurrentUser(selectedId) Then
                    ApplyAlternativeShippingAddress(selectedId, True)
                Else
                    SetCartShippingAddressIsManual(False)
                    ApplyDefaultShippingAddress()
                    SetAddressSelectionMessage("Indirizzo selezionato non disponibile. Abbiamo ripristinato l'indirizzo predefinito.")
                End If
            Else
                ApplyMainShippingAddress(True)
            End If
        Else
            ApplyDefaultShippingAddress()
        End If
    End Sub

    Private Sub StabilizeCartAddressEditUi()
        If open1 IsNot Nothing Then open1.Style.Item("display") = ""
        If panel IsNot Nothing Then
            panel.Style.Item("display") = "none"
            panel.Visible = False
        End If
        If PnlDestinazione IsNot Nothing Then PnlDestinazione.Visible = False
        If CHKPREDEFINITO IsNot Nothing Then CHKPREDEFINITO.Visible = False
        ConfigureCartAddressEditor()
        ApplyCartAddressEditorLock()
        ApplyCheckoutStepUi()
        Session("cityBinding") = 0
    End Sub

    Public Sub FillTableInfo()

        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim sqlString As String = ""
        Dim dr As MySqlDataReader

        Try

            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            conn.Open()

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text
            cmd.Parameters.AddWithValue("@id", GetUtentiIdSafe(0))
            cmd.CommandText = "SELECT * FROM utenti WHERE ID=@id"
            dr = cmd.ExecuteReader

            If dr.Read Then
                Me.lblTab_Cap.Text = dr.Item("CAP")
                If Not IsDBNull(dr.Item("CELLULARE")) Then Me.lblTab_Cell.Text = dr.Item("CELLULARE")
                Me.lblTab_CF.Text = dr.Item("CODICEFISCALE")
                Me.lblTab_Citta.Text = dr.Item("CITTA")
                If Not IsDBNull(dr.Item("FAX")) Then Me.lblTab_Fax.Text = dr.Item("FAX")
                Me.lblTab_Indirizzo.Text = dr.Item("INDIRIZZO")
                Me.lblTab_mail.Text = dr.Item("EMAIL")
                Me.lblTab_Nome.Text = dr.Item("COGNOMENOME")
                Me.lblTab_pIva.Text = dr.Item("PIVA")
                Me.lblTab_Provincia.Text = dr.Item("PROVINCIA")
                Me.lblTab_RagioneSociale.Text = dr.Item("RAGIONESOCIALE")
                Me.lblTab_Tel.Text = dr.Item("TELEFONO")
            End If

            dr.Close()
            cmd.Dispose()

        Catch ex As Exception
        LogEx(ex, "SendOrder")

        Finally

            If conn.State = ConnectionState.Open Then
                conn.Close()
                conn.Dispose()
            End If

        End Try

    End Sub

    Protected Sub ImgBtnDestinazioneSi_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs) Handles ImgBtnDestinazioneSi.Click
        If Not GuardCartSessionForSensitiveAction() Then Return
        AggiornaDestinazionePredefinita(True)
    End Sub

    Protected Sub ImgBtnDestinazioneNo_Click(ByVal sender As Object, ByVal e As System.Web.UI.ImageClickEventArgs) Handles ImgBtnDestinazioneNo.Click
        If Not GuardCartSessionForSensitiveAction() Then Return
        AggiornaDestinazionePredefinita(False)
    End Sub

    Private Sub AggiornaDestinazionePredefinita(ByVal Aggiorna As Boolean)

    Dim utentiId As Integer = GetUtentiIdSafe(0)
    If utentiId <= 0 Then Exit Sub

    Dim predefinito As Integer = 0

    ' Se richiesto, azzero tutti i predefiniti
    If Aggiorna = True Then
        Dim paramsUpd As New Dictionary(Of String, String)
        paramsUpd.Add("@UtenteId", utentiId.ToString())
        ExecuteUpdate("utentiindirizzi", "PREDEFINITO = 0", "UTENTEID=@UtenteId", paramsUpd)
        predefinito = 1
    End If

    ' Inserimento nuovo indirizzo
    Dim paramsIns As New Dictionary(Of String, String)
    paramsIns.Add("@UtenteId", utentiId.ToString())
    paramsIns.Add("@RAGIONESOCIALEA", Me.tbRagioneSocialeA.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@NOMEA", Me.tbNomeA.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@INDIRIZZOA", Me.tbIndirizzo2.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@CAPA", Me.tbCap2.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@CITTAA", getDdlCittaValue(Me.ddlCitta2).Replace("'", "''").ToUpper)
    paramsIns.Add("@PROVINCIAA", Me.tbProvincia2.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@NOTE", Me.tbNote.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@TELEFONOA", Me.tbTelefono2.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@ZONA", Me.tbZona.Text.Replace("'", "''").ToUpper)
    paramsIns.Add("@PREDEFINITO", predefinito.ToString())

    ExecuteInsert("utentiindirizzi",
                  "UTENTEID, RAGIONESOCIALEA, NOMEA, INDIRIZZOA, CAPA, CITTAA, PROVINCIAA, NOTE, TELEFONOA, ZONA, PREDEFINITO",
                  "@UtenteId, @RAGIONESOCIALEA, @NOMEA, @INDIRIZZOA, @CAPA, @CITTAA, @PROVINCIAA, @NOTE, @TELEFONOA, @ZONA, @PREDEFINITO",
                  paramsIns)

    BindLstDestinazioneLstScegliIndirizzo()
    Me.tblDestAlter.Visible = False

    Me.tbRagioneSocialeA.Text = ""
    Me.tbNomeA.Text = ""
    Me.tbIndirizzo2.Text = ""
    Me.tbCap2.Text = ""
    riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2, "")
    Me.tbProvincia2.Text = ""
    Me.tbNote.Text = ""
    Me.tbZona.Text = ""
    Me.tbTelefono2.Text = ""

    Me.RFRagioneSocialeA.Enabled = False
    Me.RFIndirizzo2.Enabled = False
    Me.RFCitta2.Enabled = False
    Me.RFProvincia2.Enabled = False
    Me.RFCap2.Enabled = False
    Me.RFTelefono2.Enabled = False

    End Sub


	Protected Sub clear_destinazione_alternativa()
		BindLstDestinazioneLstScegliIndirizzo
		Me.tbRagioneSocialeA.Text = ""
        Me.tbNomeA.Text = ""
        Me.tbIndirizzo2.Text = ""
        Me.tbCap2.Text = ""
        riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2, "")
        Me.tbProvincia2.Text = ""
        Me.tbNote.Text = ""
        Me.tbZona.Text = ""
		Me.tbTelefono2.Text = ""
	End Sub
	
    Protected Sub btnAnnullaDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnAnnullaDest.Click
        If Not GuardCartSessionForSensitiveAction() Then Return
        'btInviaOrdine.Enabled = True
		clear_destinazione_alternativa
		Session("cityBinding") = 0
    End Sub

    Protected Sub LstScegliIndirizzo_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles LstScegliIndirizzo.PreRender

    If LstScegliIndirizzo IsNot Nothing AndAlso LstScegliIndirizzo.Items.Count > 0 Then
        ApplyCurrentShippingAddress()
    Else
        ApplyMainShippingAddress(False)
    End If

    StabilizeCartAddressEditUi()

    End Sub

    Protected Sub LstScegliIndirizzo_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not IsAddressEditorActionAllowed(sender) Then Return
        Dim selectedId As Integer = 0
        Integer.TryParse(If(LstScegliIndirizzo IsNot Nothing, LstScegliIndirizzo.SelectedValue, "0"), selectedId)

        If selectedId > 0 Then
            If ShippingAddressBelongsToCurrentUser(selectedId) Then
                ApplyAlternativeShippingAddress(selectedId, True)
                SetAddressSelectionMessage("Indirizzo di spedizione aggiornato.")
            Else
                SetCartShippingAddressIsManual(False)
                ApplyDefaultShippingAddress()
                SetAddressSelectionMessage("Indirizzo selezionato non disponibile. Abbiamo ripristinato l'indirizzo predefinito.")
            End If
        Else
            ApplyMainShippingAddress(True)
            SetAddressSelectionMessage("Indirizzo di spedizione aggiornato.")
        End If

        StabilizeCartAddressEditUi()
    End Sub

    Protected Sub btnCartAddressAdd_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not GuardCartSessionForSensitiveAction() Then Return
        If GetUtentiIdSafe(0) <= 0 Then
            SetAddressSelectionMessage("Accedi per aggiungere un indirizzo di spedizione.")
            Return
        End If

        ClearCartAddressEditorFields()
        SetCheckoutStep("checkout")
        SetCartAddressEditorState(True, "add", 0)
        SetAddressSelectionMessage("Aggiungi un nuovo indirizzo senza uscire dal carrello.")
        ConfigureCartAddressEditor()
        ApplyCartAddressEditorLock()
    End Sub

    Protected Sub btnCartAddressEdit_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not GuardCartSessionForSensitiveAction() Then Return
        Dim utentiId As Integer = GetUtentiIdSafe(0)
        If utentiId <= 0 Then
            SetAddressSelectionMessage("Accedi per modificare un indirizzo di spedizione.")
            Return
        End If

        Dim selectedId As Integer = GetCartShippingAddressId()
        If LstScegliIndirizzo IsNot Nothing Then
            Integer.TryParse(If(LstScegliIndirizzo.SelectedValue, "0"), selectedId)
        End If

        If selectedId <= 0 Then
            SetCartAddressEditorState(False, "add", 0)
            SetAddressSelectionMessage("L'indirizzo principale si modifica dai dettagli account. Puoi aggiungere una nuova sede alternativa da qui.")
            Return
        End If

        Dim row As DataRow = LoadAlternativeAddressRow(utentiId, selectedId)
        If row Is Nothing Then
            SetCartAddressEditorState(False, "add", 0)
            SetAddressSelectionMessage("Indirizzo selezionato non disponibile. Abbiamo ripristinato il controllo del carrello.")
            ApplyCurrentShippingAddress()
            Return
        End If

        FillCartAddressEditor(row)
        SetCheckoutStep("checkout")
        SetCartAddressEditorState(True, "edit", selectedId)
        SetAddressSelectionMessage("Modifica l'indirizzo selezionato senza uscire dal carrello.")
        ConfigureCartAddressEditor()
        ApplyCartAddressEditorLock()
    End Sub

    Protected Sub btnCartAddressCancel_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not GuardCartSessionForSensitiveAction() Then Return
        SetCartAddressEditorState(False, "add", 0)
        ClearCartAddressEditorFields()
        SetAddressSelectionMessage("Modifica indirizzo annullata.")
        ApplyCurrentShippingAddress()
        StabilizeCartAddressEditUi()
    End Sub

    Protected Sub tbCartCapA_TextChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not GuardCartSessionForSensitiveAction() Then Return
        SetCartAddressEditorState(True, GetCartAddressEditorMode(), GetCartAddressEditorId())
        ResolveCartAddressCap()
        ConfigureCartAddressEditor()
    End Sub

    Protected Sub ddlCartCittaA_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not GuardCartSessionForSensitiveAction() Then Return
        SetCartAddressEditorState(True, GetCartAddressEditorMode(), GetCartAddressEditorId())
        ResolveCartAddressCap(If(ddlCartCittaA IsNot Nothing, ddlCartCittaA.SelectedValue, ""))
        ConfigureCartAddressEditor()
    End Sub

    Protected Sub btnCartAddressSave_Click(ByVal sender As Object, ByVal e As System.EventArgs)
        If Not GuardCartSessionForSensitiveAction() Then Return
        Dim utentiId As Integer = GetUtentiIdSafe(0)
        If utentiId <= 0 Then
            SetCartAddressEditorMessage("Accedi per salvare un indirizzo.", True)
            Return
        End If

        ResolveCartAddressCap(If(ddlCartCittaA IsNot Nothing AndAlso ddlCartCittaA.Visible, ddlCartCittaA.SelectedValue, ""))

        Dim errors As List(Of String) = ValidateCartAddressEditor()
        If errors.Count > 0 Then
            SetCartAddressEditorState(True, GetCartAddressEditorMode(), GetCartAddressEditorId())
            SetCartAddressEditorMessage(String.Join(" ", errors.ToArray()), True)
            ConfigureCartAddressEditor()
            Return
        End If

        Try
            Dim mode As String = GetCartAddressEditorMode()
            Dim addressId As Integer = GetCartAddressEditorId()
            Dim savedId As Integer = SaveCartAddressInline(utentiId, mode, addressId, chkCartAddressSetDefault.Checked)

            If savedId <= 0 Then
                SetCartAddressEditorState(True, mode, addressId)
                SetCartAddressEditorMessage("Non e stato possibile salvare l'indirizzo selezionato.", True)
                ConfigureCartAddressEditor()
                Return
            End If

            BindLstDestinazioneLstScegliIndirizzo()
            If chkCartAddressUseForOrder Is Nothing OrElse chkCartAddressUseForOrder.Checked Then
                ApplyAlternativeShippingAddress(savedId, True)
                SetAddressSelectionMessage("Indirizzo salvato e selezionato per questo ordine.")
            Else
                ApplyCurrentShippingAddress()
                SetAddressSelectionMessage("Indirizzo salvato. La scelta di spedizione corrente resta invariata.")
            End If

            SetCartAddressEditorState(False, "add", 0)
            ClearCartAddressEditorFields()
            StabilizeCartAddressEditUi()
        Catch ex As Exception
            LogEx(ex, "btnCartAddressSave_Click")
            SetCartAddressEditorState(True, GetCartAddressEditorMode(), GetCartAddressEditorId())
            SetCartAddressEditorMessage("Non e stato possibile salvare l'indirizzo. Riprova tra qualche minuto.", True)
            ConfigureCartAddressEditor()
        End Try
    End Sub
	
    Protected Sub LstDestinazione_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles LstDestinazione.PreRender
        'If LstDestinazione.SelectedValue <= 0 Then
        '    LstDestinazione.SelectedValue = calcola_predefinito_destinazione_alternativa()
        'End If
		
        REM Session("DESTINAZIONEALTERNATIVA") = LstDestinazione.SelectedItem.Value

		REM btnElimDest.enabled = false
		REM btnModDest.enabled = false
		REM if LstDestinazione.Items(0).value = 0 then
			REM if Session("DESTINAZIONEALTERNATIVA") > 0 then
				REM LstDestinazione.Items.RemoveAt(0)
				REM btnModDest.enabled = true
				REM if LstDestinazione.items.count > 1 Then
					REM btnElimDest.enabled = true
				REM End If
			REM End If
		REM Else
			REM if LstDestinazione.items.count > 1 Then
				REM btnElimDest.enabled = true
				REM btnModDest.enabled = true
			REM End If
		REM End If

        REM 'Aggiorno i campi Text sottostanti per dar modo all'utente di modificare o inserire una nuova destinazione in modo facile
        REM if Session("VECCHIADESTINAZIONEALTERNATIVA") <> Session("DESTINAZIONEALTERNATIVA") Then
			REM compila_campi_destinazione_alternativa_o_indirizzo_spedizione(LstDestinazione.SelectedValue,Lst.destinazioneAlternativa)
			REM Session("VECCHIADESTINAZIONEALTERNATIVA") = Session("DESTINAZIONEALTERNATIVA")
		REM End if
    End Sub

    Protected Sub LstDestinazione_SelectedIndexChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles LstDestinazione.SelectedIndexChanged
        If Not IsAddressEditorActionAllowed(sender) Then Return
		Session("VECCHIADESTINAZIONEALTERNATIVA") = Session("DESTINAZIONEALTERNATIVA")
        'If LstDestinazione.SelectedItem.Value <> "0" Then
        '    Session("DESTINAZIONEALTERNATIVA") = LstDestinazione.SelectedItem.Value
        'Else
        '    Session("DESTINAZIONEALTERNATIVA") = 0
        'End If
		
    End Sub

    Function calcola_indirizzo_spedizione_predefinito() As Integer
        Try
            Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(HttpContext.Current)
            If identity Is Nothing OrElse Not identity.IsComplete Then Return 0
            Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                connection.Open()
                If Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Return 0
                Dim table As DataTable = CheckoutAddressService.LoadAlternativeAddresses(connection, Nothing, identity)
                For Each row As DataRow In table.Rows
                    If SafeIntFromDb(row("Predefinito"), 0) = 1 Then Return SafeIntFromDb(row("Id"), 0)
                Next
            End Using
        Catch ex As Exception
            LogEx(ex, "calcola_indirizzo_spedizione_predefinito")
        End Try
        Return 0
    End Function

    Private Function compila_campi_destinazione_alternativa_o_indirizzo_spedizione(ByVal idDestinazione As Integer, ByVal tipolst As Lst) As Integer

    Dim utentiId As Integer = GetUtentiIdSafe(0)
    If utentiId <= 0 Then Return 0
    If idDestinazione <= 0 Then Return 0

    Try
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()

            Using cmd As New MySqlCommand("SELECT * FROM utentiindirizzi WHERE ID=@id AND UtenteId=@UtentiId LIMIT 1", conn)
                cmd.CommandType = CommandType.Text
                cmd.Parameters.AddWithValue("@id", idDestinazione)
                cmd.Parameters.AddWithValue("@UtentiId", utentiId)

                Using dr As MySqlDataReader = cmd.ExecuteReader()
                    If dr.Read() Then

                        If tipolst = Lst.destinazioneAlternativa Then

                            tbRagioneSocialeA.Text = If(IsDBNull(dr("RagioneSocialeA")), "", dr("RagioneSocialeA").ToString())
                            tbNomeA.Text = If(IsDBNull(dr("NomeA")), "", dr("NomeA").ToString())
                            tbIndirizzo2.Text = If(IsDBNull(dr("IndirizzoA")), "", dr("IndirizzoA").ToString())

                            Dim capA As String = If(IsDBNull(dr("CapA")), "", dr("CapA").ToString())
                            Dim cittaA As String = If(IsDBNull(dr("CittaA")), "", dr("CittaA").ToString())

                            riempi_ddl_citta(capA, ddlCitta2, tbProvincia2, cittaA)

                            tbCap2.Text = capA
                            tbProvincia2.Text = If(IsDBNull(dr("ProvinciaA")), "", dr("ProvinciaA").ToString())
                            tbZona.Text = If(IsDBNull(dr("Zona")), "", dr("Zona").ToString())
                            tbTelefono2.Text = If(IsDBNull(dr("TelefonoA")), "", dr("TelefonoA").ToString())
                            tbNote.Text = If(IsDBNull(dr("Note")), "", dr("Note").ToString())

                            Dim pref As Integer = 0
                            If Not IsDBNull(dr("Predefinito")) Then Integer.TryParse(dr("Predefinito").ToString(), pref)
                            CHKPREDEFINITO.Checked = (pref = 1)

                        Else
                            lblTab_RagioneSocialeSpedizione.Text = If(IsDBNull(dr("RagioneSocialeA")), "", dr("RagioneSocialeA").ToString())
                            lblTab_NomeSpedizione.Text = If(IsDBNull(dr("NomeA")), "", dr("NomeA").ToString())
                            lblTab_IndirizzoSpedizione.Text = If(IsDBNull(dr("IndirizzoA")), "", dr("IndirizzoA").ToString())
                            lblTab_CittaSpedizione.Text = If(IsDBNull(dr("CittaA")), "", dr("CittaA").ToString())
                            lblTab_CapSpedizione.Text = If(IsDBNull(dr("CapA")), "", dr("CapA").ToString())
                            lblTab_ProvinciaSpedizione.Text = If(IsDBNull(dr("ProvinciaA")), "", dr("ProvinciaA").ToString())
                            lblTab_ZonaSpedizione.Text = If(IsDBNull(dr("Zona")), "", dr("Zona").ToString())
                            lblTab_TelSpedizione.Text = If(IsDBNull(dr("TelefonoA")), "", dr("TelefonoA").ToString())
                            lblTab_NotaDestinazione.Text = If(IsDBNull(dr("Note")), "", dr("Note").ToString())
                        End If

                    End If
                End Using
            End Using
        End Using

    Catch ex As Exception
        LogEx(ex, "compila_campi_destinazione_alternativa_o_indirizzo_spedizione")
    End Try

    Return 0
End Function

    Protected Sub gvArticoliGratis_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles gvArticoliGratis.PreRender
    Dim i As Integer

    For i = 0 To gvArticoliGratis.Items.Count - 1

        Dim img As Image = TryCast(gvArticoliGratis.Items(i).FindControl("imgDispo"), Image)
        Dim dispo As Label = TryCast(gvArticoliGratis.Items(i).FindControl("lblDispo"), Label)
        Dim arrivo As Label = TryCast(gvArticoliGratis.Items(i).FindControl("lblArrivo"), Label)
        Dim importo As Label = TryCast(gvArticoliGratis.Items(i).FindControl("lblImporto"), Label)
        Dim importoIvato As Label = TryCast(gvArticoliGratis.Items(i).FindControl("lblImportoIvato"), Label)
        Dim peso As Label = TryCast(gvArticoliGratis.Items(i).FindControl("lblPeso"), Label)
        Dim tbQta As TextBox = TryCast(gvArticoliGratis.Items(i).FindControl("tbQta"), TextBox)

        Dim qtaRiga As Integer = SafeIntFromText(If(tbQta IsNot Nothing, tbQta.Text, "0"), 0)
        qta += qtaRiga

        If qtaRiga <= 0 Then
            Continue For
        End If

        ' visibilitÃ  prezzi e totale merce
        If IvaTipo = 1 Then
            If importo IsNot Nothing Then importo.Visible = True
            If importoIvato IsNot Nothing Then importoIvato.Visible = False
            Dim lblPrezzo As Control = gvArticoliGratis.Items(i).FindControl("lblprezzo")
            Dim lblPrezzoIvato As Control = gvArticoliGratis.Items(i).FindControl("lblprezzoivato")
            If lblPrezzo IsNot Nothing Then lblPrezzo.Visible = True
            If lblPrezzoIvato IsNot Nothing Then lblPrezzoIvato.Visible = False

            TotaleMerce += SafeDblFromText(If(importo IsNot Nothing, importo.Text, "0"), 0)

        Else
            If importo IsNot Nothing Then importo.Visible = False
            If importoIvato IsNot Nothing Then importoIvato.Visible = True
            Dim lblPrezzo As Control = gvArticoliGratis.Items(i).FindControl("lblprezzo")
            Dim lblPrezzoIvato As Control = gvArticoliGratis.Items(i).FindControl("lblprezzoivato")
            If lblPrezzo IsNot Nothing Then lblPrezzo.Visible = False
            If lblPrezzoIvato IsNot Nothing Then lblPrezzoIvato.Visible = True

            TotaleMerce += SafeDblFromText(If(importoIvato IsNot Nothing, importoIvato.Text, "0"), 0)
        End If

        Session("TotaleMerce") = TotaleMerce
        Me.lblCartSubtotalOnly.Text = FormatCurrencyIt(TotaleMerce)

        Dim impNetto As Double = SafeDblFromText(If(importo IsNot Nothing, importo.Text, "0"), 0)
        Dim impIvato As Double = SafeDblFromText(If(importoIvato IsNot Nothing, importoIvato.Text, "0"), 0)

        If Not _shippingEligibilityRebuiltThisRequest Then
            imponibile += impNetto
            imponibile_gratis += impNetto
        End If
        calcolo_iva += (impIvato - impNetto)

        totale += impIvato

        Dim pesoVal As Double = SafeDblFromText(If(peso IsNot Nothing, peso.Text, "0"), 0)
        If Not _shippingEligibilityRebuiltThisRequest AndAlso pesoVal <> 0 Then
            pesoTotale += pesoVal
        End If

        ' disponibilitÃ 
        If DispoTipo = 1 Then
            Dim dispoDouble As Double = 0
            Dim dispoTxt As String = If(If(dispo IsNot Nothing, dispo.Text, ""), "").Replace("âˆ’", "-").Replace(">", "").Trim()
            Double.TryParse(dispoTxt.Replace(",", "."), NumberStyles.Any, CultureInfo.InvariantCulture, dispoDouble)

            If dispoDouble > DispoMinima Then
                If img IsNot Nothing Then
                    img.ImageUrl = "~/images/verde.gif"
                    img.AlternateText = "Disponibile"
                End If
            ElseIf dispoDouble > 0 Then
                If img IsNot Nothing Then
                    img.ImageUrl = "~/images/giallo.gif"
                    img.AlternateText = "DisponibilitÃ  Scarsa"
                End If
            Else
                Dim arrivoDouble As Double = 0
                Dim arrTxt As String = If(arrivo IsNot Nothing, arrivo.Text, "0")
                Double.TryParse(arrTxt.Replace(",", "."), NumberStyles.Any, CultureInfo.InvariantCulture, arrivoDouble)

                If arrivoDouble > 0 Then
                    If img IsNot Nothing Then
                        img.ImageUrl = "~/images/azzurro.gif"
                        img.AlternateText = "In Arrivo"
                    End If
                Else
                    If img IsNot Nothing Then
                        img.ImageUrl = "~/images/rosso.gif"
                        img.AlternateText = "Non Disponibile"
                    End If
                End If
            End If
        ElseIf DispoTipo = 2 Then
            If img IsNot Nothing Then img.Visible = False
        End If

    Next
    ApplyRepeaterItemLock(gvArticoliGratis, Not IsAddressEditModeActive())
    End Sub


    Protected Sub gvVettoriPromo_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles gvVettoriPromo.PreRender
        UpdateFreeShippingGoalNotice()
        If _shippingRebuildAttemptedThisRequest Then Return
        ApplyPromoCandidate(True)
    End Sub

Private Sub ApplyPromoCandidate(ByVal selectAsDefault As Boolean)
    If indice_riga_da_selezionare >= 2 AndAlso
       indice_riga_da_selezionare - 2 < gvVettoriPromo.Rows.Count Then
        Dim radio As Control = gvVettoriPromo.Rows(indice_riga_da_selezionare - 2).FindControl("rbSpedizione")
        If radio IsNot Nothing Then
            RbSetEnabled(radio, True)
            If selectAsDefault Then
                RbSetChecked(radio, True)
                Selezionato_Vettore_Promo = 1
            End If
        End If
    End If
    Panel_SpedizioneGratis.Visible = If(_currentShippingSnapshot Is Nothing,
        imponibile - imponibile_gratis = 0, _currentShippingSnapshot.AllItemsFreeShipping)
End Sub

Private Function GetConfiguredSpecialFreeShippingCarrierId() As Integer
    ' Preserve the existing legacy mapping; it is not a new tenant policy.
    Return If(GetSessionInt("AziendaID", 0) = 1, -1, -2)
End Function

    Protected Sub rbSpedizioneGratis_PreRender(ByVal sender As Object, ByVal e As System.EventArgs) Handles rbSpedizioneGratis.PreRender
        If _shippingRebuildAttemptedThisRequest Then Return
        If RbGetChecked(rbSpedizioneGratis) Then ApplySpecialFreeShippingSelection()
    End Sub

Private Function ApplySpecialFreeShippingSelection() As Boolean
    Dim carrierId As Integer = GetConfiguredSpecialFreeShippingCarrierId()
    If _specialFreeShippingAppliedThisRequest Then
        Return SafeIntFromDb(tbVettoriId.Text, 0) = carrierId
    End If
    If Not RbGetChecked(rbSpedizioneGratis) Then Return False
    Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
        connection.Open()
        Using command As New MySqlCommand(
            "SELECT * FROM vettori WHERE id=?id AND AziendeId=?aziendaId AND Abilitato=1 AND Web=1",
            connection)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = carrierId
            command.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = GetSessionInt("AziendaID", 0)
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return False
                For Each grid As GridView In New GridView() {gvVettoriPromo, gvVettori}
                    For Each row As GridViewRow In grid.Rows
                        RbSetChecked(row.FindControl("rbSpedizione"), False)
                    Next
                Next
                lblSpeseSped.Text = FormatCurrencyIt(0D)
                tbVettoriId.Text = carrierId.ToString(CultureInfo.InvariantCulture)
                rbSpedizioneGratis.Value = carrierId.ToString(CultureInfo.InvariantCulture)
                Dim charges As New CarrierCharges()
                Dim readOk As Boolean =
                    TryReadCarrierCharge(reader("AssicurazionePercentuale"), charges.InsurancePercent) AndAlso
                    TryReadCarrierCharge(reader("AssicurazioneMinimo"), charges.InsuranceMinimum) AndAlso
                    TryReadCarrierCharge(reader("ContrassegnoPercentuale"), charges.CodPercent) AndAlso
                    TryReadCarrierCharge(reader("ContrassegnoFisso"), charges.CodFixed) AndAlso
                    TryReadCarrierCharge(reader("ContrassegnoMinimo"), charges.CodMinimum)
                Dim insuranceAvailable As Boolean = ApplyCarrierCharges(readOk, charges)
                If Not insuranceAvailable Then cbAssicurazione.Checked = False
                cbAssicurazione.Enabled = insuranceAvailable
                AggiornaSpeseAssicurazione()
                If Not readOk Then Return False
            End Using
        End Using
    End Using
    Session("Iva_Vettori") = IvaVettore(carrierId)
    _specialFreeShippingAppliedThisRequest = True
    Return True
End Function


    Protected Sub Page_PreRenderComplete(ByVal sender As Object, ByVal e As System.EventArgs) Handles Me.PreRenderComplete
        'Nascondo i Pannelli quando non ci sono articoli nel carrello
        If (Me.gvArticoliGratis.Items.Count = 0) And (Me.Repeater1.items.Count = 0) Then
            Me.Panel_Unico.Visible = False
            Me.btContinua.Enabled = True
        Else
            Me.Panel_Unico.Visible = True
        End If

        ' PAYPAL-FAILED-PAYMENT-GUIDE-1A: a carrello vuoto il passo di pagamento aperto dalla guida si richiude e la guida non compare.
        If (Me.gvArticoliGratis.Items.Count = 0 AndAlso Me.Repeater1.Items.Count = 0 OrElse Not _cartHasItems) AndAlso String.Equals(Request.QueryString("payguide"), "1", StringComparison.OrdinalIgnoreCase) Then
            tOrdine.Visible = False : SetCheckoutStep("cart") : ApplyCheckoutStepUi()
        End If
        ApplyPaymentGuide()

        If (controlla_articoli_quantita_zero() = 0) Then
            Qnt_Errata.Visible = True
        End If

        'Aggiorno una sola volta i prezzi degli articoli nel carrello
        'If (Request.QueryString("update") = Nothing) And (controlla_articoli_quantita_zero() = 1) Then
        'Aggiorna_Prezzi_Carrello()
        'Response.Redirect("carrello.aspx?update=1")
        'End If

        'Buono Sconto
        If (Val(Session("BuonoSconto_id")) > 0) Then
            TB_BuonoSconto.Text = getBuonoScontoCodice(Val(Session("BuonoSconto_id")))
            TB_BuonoSconto.Enabled = False
        Else
            TB_BuonoSconto.Enabled = True

            checkOKBuonoSconto.Visible = False
            lblBuonoSconto.Text = FormatCurrencyIt(0D)
            lblBuonoScontoIVA.Text = FormatCurrencyIt(0D)
        End If

        If ((gvArticoliGratis.Items.Count > 0) Or (Repeater1.items.Count > 0)) AndAlso Not IsAddressEditModeActive() Then
            TB_BuonoSconto_TextChanged(TB_BuonoSconto, New System.EventArgs)
            GV_BuoniSconti.DataBind()
        Else
            GV_BuoniSconti.Visible = False
            Session("BuonoSconto_id") = 0
        End If

        'Aggiorno i Pagamenti ed i relativi costi
        'LeggiPagamenti()

        'Aggiorno il valore del Buono Sconto
        If GV_BuoniSconti.Rows.Count > 0 Then
            Dim scontoPercentuale As Label = GV_BuoniSconti.Rows(0).Cells(0).FindControl("lbl_Percentuale_BuonoSconto")
            Dim scontoFisso As Label = GV_BuoniSconti.Rows(0).Cells(0).FindControl("lbl_scontoFisso_BuonoSconto")
            Dim scontoVettore As Label = GV_BuoniSconti.Rows(0).Cells(0).FindControl("lbl_scontoVettore")
            Dim valoreBuonoSconto As Label = GV_BuoniSconti.Rows(0).Cells(0).FindControl("lbl_valore_BuonoSconto")
            Dim totSconto As Label = GV_BuoniSconti.Rows(0).Cells(0).FindControl("lbl_TotSconto")

            'Controllo che lo sconto da applicare non sia uno sconto vettore
    If Val(scontoVettore.Text) = 1 Then

    Dim spedTmp As Double = SafeMoney(lblSpeseSped.Text, 0)
    Dim ivaVettTmp As Double = SafeDblFromText(If(Session("Iva_Vettori"), "0").ToString(), 0)

    Dim scontoSped As Double = -(spedTmp + (spedTmp * (ivaVettTmp / 100)))
    lblBuonoSconto.Text = FormatCurrencyIt(scontoSped)

    Else

    Dim perc As Double = SafeDblFromText(scontoPercentuale.Text, 0)
    Dim valore As Double = SafeDblFromText(valoreBuonoSconto.Text, 0)

    Dim scontoCalc As Double
    If perc > 0 Then
        scontoCalc = (SafeDbl(TotaleMerce, 0) / 100) * valore
    Else
        scontoCalc = valore
    End If

    lblBuonoSconto.Text = FormatCurrencyIt(-scontoCalc)

    End If

    ' Il carrello e il checkout sono superfici private/transazionali:
    ' noindex/nofollow, nessuna canonical e nessun markup strutturato pubblico.
AddOrReplaceMeta(Me.Page, "robots", "noindex, nofollow")


            ' IVA per scorporare il buono: la stessa aliquota che l'ordine ricevera (ResolveCouponVatValue)
            Dim ivaBuonoPerc As Double = ResolveCouponVatValue()


            Dim buonoTot As Double = SafeMoney(lblBuonoSconto.Text, 0) ' totale sconto (negativo)
            Dim buonoImp As Double = Math.Round(buonoTot / (1 + (ivaBuonoPerc / 100)), 2, MidpointRounding.AwayFromZero)
            Dim buonoIva As Double = Math.Round(buonoTot - buonoImp, 2, MidpointRounding.AwayFromZero)

            lblBuonoScontoIVA.Text = FormatCurrencyIt(buonoIva)
            lblBuonoSconto.Text = FormatCurrencyIt(buonoImp)

            Dim totBuono As Double = SafeMoney(lblBuonoSconto.Text, 0) + SafeMoney(lblBuonoScontoIVA.Text, 0)
            totSconto.Text =
            IIf(SafeDblFromText(scontoPercentuale.Text, 0) > 0,
        "Sconto in percentuale " & SafeDblFromText(valoreBuonoSconto.Text, 0) & "%",
        IIf(Val(scontoVettore.Text) > 0, "SPEDIZIONE OMAGGIO", "Sconto fisso euro " & SafeDblFromText(valoreBuonoSconto.Text, 0))) &
        "<br/>" & FormatCurrencyIt(totBuono)
        End If

        ' IVA e totale mostrati: dal database (Carrello_Totali), con gli stessi ingressi dell'ordine. Al passo di
        ' conferma il totale e quello sigillato nella bozza (BindCheckoutConfirmSummary): dopo il sigillo non si ricalcola.
        If Not IsCheckoutConfirmStep() Then ApplyDbTotalsToLabels()

        'Simulo il Click del tasto btCompleta
        'If Page.IsPostBack = False Then
        '    btCompleta_Click(sender, e)
        '    LeggiPagamenti()
        '    LeggiVettori()
        'End If

        ' Mostra l'input buono sconto solo nello step Spedizione e checkout.
        ' Lo step carrello resta focalizzato su articoli e subtotale prodotti.
        Dim showDiscountInput As Boolean = _
            (GetSessionInt("AbilitaBuoniScontiCarrello", 0) = 1) AndAlso _
            (qta > 0) AndAlso _
            IsCheckoutStepVisible() AndAlso _
            (Not IsCheckoutConfirmStep())

        Panel_BuoniSconto.Visible = showDiscountInput
        ApplyCartAddressEditorLock()
        BindCartRecentlyViewed()
        Session(OrderInventoryAvailabilityService.SessionLineKeysKey) = Nothing
        ' Reassert after child PreRender and address-editor UI can change controls.
        ApplyCartReadAvailabilityUi()
        BindCartBanner()
    End Sub

    'Restituisce 1, se il controllo Ã¨ andato a buon fine, altrimenti 0
    Function controlla_articoli_quantita_zero() As Integer
        Dim row As RepeaterItem
        Dim parsedQuantity As Integer

        'Controllo che non ci siano articoli con quantitÃ  zero
        If Repeater1.items.Count > 0 Then
            For Each row In Repeater1.items
                Dim Qta As TextBox = row.FindControl("tbQta")
                If Not CartQuantityRule.TryParseLineText(Qta.Text, parsedQuantity) Then
                    Return 0
                End If
            Next
        End If

        'Controllo che non ci siano articoli con quantitÃ  zero
        If Me.gvArticoliGratis.items.Count > 0 Then
            For Each row In gvArticoliGratis.items
                Dim Qta As TextBox = row.FindControl("tbQta")
                If Not CartQuantityRule.TryParseLineText(Qta.Text, parsedQuantity) Then
                    Return 0
                End If
            Next
        End If

        Return 1
    End Function

    Private Sub EnsureCartUpdateRequestId()
        Dim normalized As String = String.Empty
        If Not CartMutationIdempotencyService.NormalizeRequestId(
            Convert.ToString(ViewState(CART_UPDATE_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture), normalized) Then
            ViewState(CART_UPDATE_REQUEST_VIEWSTATE_KEY) = CartMutationIdempotencyService.CreateRequestId()
        End If
    End Sub

    Private Sub StoreCartUpdateIntentError()
        _cartPriceRevalidationBlockedThisRequest = True
        CartPriceRevalidationHelper.StoreResultInSession(HttpContext.Current,
            New CartPriceRevalidationResult With {
                .HasBlockingError = True,
                .ErrorMessage = "Non è stato possibile aggiornare il carrello. Ricarica la pagina e riprova."
            })
    End Sub

    Private Function TryBuildCartQuantityMutationRequests(
        ByRef requests As List(Of CartQuantityMutationRequest)) As Boolean
        requests = New List(Of CartQuantityMutationRequest)()

        Dim rows As New List(Of CartRowInfo)()
        If Repeater1 IsNot Nothing AndAlso Repeater1.Items IsNot Nothing Then
            For Each item As RepeaterItem In Repeater1.Items
                Dim row As CartRowInfo = ReadCartRowFromItem(item)
                If row.Id > 0 AndAlso row.ArtId > 0 Then rows.Add(row)
            Next
        End If
        If gvArticoliGratis IsNot Nothing AndAlso gvArticoliGratis.Items IsNot Nothing Then
            For Each item As RepeaterItem In gvArticoliGratis.Items
                Dim row As CartRowInfo = ReadCartRowFromItem(item)
                If row.Id > 0 AndAlso row.ArtId > 0 Then rows.Add(row)
            Next
        End If

        If rows.Count = 0 Then Return True

        For Each row As CartRowInfo In rows
            If Not CartQuantityRule.IsValidLineQuantity(row.Qnt) Then
                Qnt_Errata.Visible = True
                Dim invalidQuantity As New CartPriceRevalidationResult() With {
                    .HasBlockingError = True,
                    .ErrorMessage = CartQuantityRule.InvalidLineQuantityMessage
                }
                _cartPriceRevalidationBlockedThisRequest = True
                CartPriceRevalidationHelper.StoreResultInSession(HttpContext.Current, invalidQuantity)
                Return False
            End If
            requests.Add(New CartQuantityMutationRequest() With {.CartRowId = row.Id, .Quantity = row.Qnt})
        Next
        Return True
    End Function

    Function Aggiorna_Prezzi_Carrello(
        Optional ByVal preparedRequests As IList(Of CartQuantityMutationRequest) = Nothing) As CartPriceRevalidationResult
        If _carrelloAggiornatoThisRequest Then Return Nothing
        _carrelloAggiornatoThisRequest = True
        Dim requests As IList(Of CartQuantityMutationRequest) = preparedRequests
        If requests Is Nothing Then
            Dim built As List(Of CartQuantityMutationRequest) = Nothing
            If Not TryBuildCartQuantityMutationRequests(built) Then Return Nothing
            requests = built
        End If
        If requests.Count = 0 Then Return Nothing

        Dim owner As CartStorefrontOwnerScope = CartStorefrontOwnerContext.ResolveForMutation(HttpContext.Current)
        If owner Is Nothing Then
            _cartPriceRevalidationBlockedThisRequest = True
            Return Nothing
        End If
        Dim loginId As Integer = owner.LoginId
        Dim sessionId As String = owner.SessionId
        Dim listino As Integer = owner.Listino
        Dim revalidation As CartPriceRevalidationResult = CartMutationService.UpdateStandardQuantities(
            HttpContext.Current, loginId, sessionId, listino, requests)
        If revalidation Is Nothing OrElse revalidation.HasBlockingError OrElse
           revalidation.HasTechnicalError OrElse revalidation.HasCommercialRuleError OrElse
           revalidation.HasChanges Then
            _cartPriceRevalidationBlockedThisRequest = True
            CartPriceRevalidationHelper.StoreResultInSession(HttpContext.Current, revalidation)
        End If
        Return revalidation
    End Function
    Protected Sub btCompleta_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btCompleta.Click
        If Not IsAddressEditorActionAllowed(sender) Then Return
        If GetLoginIdSafe(0) <= 0 Then
            Session.Item("StavonelCarrello") = 1
            SafeRedirectLocal("/carrello.aspx?loginrequired=1#ksCartLoginRequired")
            Return
        End If

        'Aggiorno i prodotti e il prezzo
        Aggiorna_Prezzi_Carrello()
        If _cartPriceRevalidationBlockedThisRequest Then
            SetCheckoutStep("cart")
            SafeRedirectLocal("carrello.aspx?pricechanged=1")
            Return
        End If

        'Disabilito il completa ordine, quando giÃ  cliccato
        Me.btCompleta.Visible = False

        If Me.tOrdine.Visible = True Then
            Me.tOrdine.Visible = False
            SetCheckoutStep("cart")
            Me.TableConteggi.Visible = False
            Me.btAggiorna.Enabled = True
            Me.btContinua.Enabled = True
            Me.btSvuota.Enabled = True
            'Me.Repeater1.DataBind()
            Me.lblPagamento.Text = FormatCurrencyIt(0D)
            Me.lblSpeseSped.Text = FormatCurrencyIt(0D)
            Me.lblSpeseAss.Text = FormatCurrencyIt(0D)
            Me.lblPagamento.Text = FormatCurrencyIt(0D)
        Else
            Me.TableConteggi.Visible = True
            Me.tOrdine.Visible = True
            SetCheckoutStep("checkout")
            Me.btAggiorna.Enabled = True
            Me.btContinua.Enabled = True
            Me.btSvuota.Enabled = True
        End If


        FillTableInfo()

        BindLstDestinazioneLstScegliIndirizzo
        ApplyCurrentShippingAddress()
        ApplyCheckoutStepUi()

        'Me.LblDescrDest.Text = "Destinazione predefinita: " & vbCrLf & Me.getIndirizzoPrincipale

    End Sub

Protected Sub btnVaiConfermaOrdine_Click(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not IsAddressEditorActionAllowed(sender) Then Return
    MoveToCheckoutConfirmStep()
End Sub

Protected Sub lnkCheckoutStep1_Click(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not IsAddressEditorActionAllowed(sender) Then Return
    SetCheckoutStep("cart")
    If tOrdine IsNot Nothing Then tOrdine.Visible = False
    If TableConteggi IsNot Nothing Then TableConteggi.Visible = False
    ApplyCheckoutStepUi()
End Sub

Protected Sub lnkCheckoutStep2_Click(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not IsAddressEditorActionAllowed(sender) Then Return
    If GetLoginIdSafe(0) <= 0 Then
        Session.Item("StavonelCarrello") = 1
        SafeRedirectLocal("/carrello.aspx?loginrequired=1#ksCartLoginRequired")
        Return
    End If
    Aggiorna_Prezzi_Carrello()
    If _cartPriceRevalidationBlockedThisRequest Then
        SetCheckoutStep("cart")
        SafeRedirectLocal("carrello.aspx?pricechanged=1")
        Return
    End If
    SetCheckoutStep("checkout")
    ApplyCheckoutStepUi()
End Sub

Protected Sub lnkCheckoutStep3_Click(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not IsAddressEditorActionAllowed(sender) Then Return
    MoveToCheckoutConfirmStep()
End Sub

Private Sub MoveToCheckoutConfirmStep()
    If GetLoginIdSafe(0) <= 0 Then
        Session.Item("StavonelCarrello") = 1
        SafeRedirectLocal("/carrello.aspx?loginrequired=1#ksCartLoginRequired")
        Return
    End If
    Aggiorna_Prezzi_Carrello()
    If _cartPriceRevalidationBlockedThisRequest Then
        SetCheckoutStep("cart")
        SafeRedirectLocal("carrello.aspx?pricechanged=1")
        Return
    End If
    Dim currentDeliveryId As Integer
    If Not TryRebuildAndValidateCurrentDeliverySelection(True, currentDeliveryId) Then
        ShowCurrentShippingSelectionFailure()
        Return
    End If
    LeggiPagamenti()
    StoreCheckoutOrderSession(4, "Ordine")
    If Not ValidateCheckoutBeforeConfirm() Then
        SetCheckoutStep("checkout")
        ApplyCheckoutStepUi()
        Return
    End If
    Dim draft As CheckoutDraftState = Nothing
    Dim draftFailure As CheckoutFailureReason = CheckoutFailureReason.CartInvalid
    If Not TryCaptureAuthoritativeCheckoutDraft(4, draft, draftFailure) Then
        SetCheckoutStep("checkout")
        ' CHECKOUT-COD-REFUSAL-MESSAGE-1A: il rifiuto del contrassegno e mostrato come errore (gli altri motivi restano come prima).
        SetAddressSelectionMessage(CheckoutFailureRecoveryService.BuildUserMessage(draftFailure, String.Empty),
                                   draftFailure = CheckoutFailureReason.CashOnDeliveryNotOffered)
        ApplyCheckoutStepUi()
        Return
    End If
    SetCheckoutStep("confirm")
    ApplyCheckoutStepUi()
End Sub

Protected Sub btnModificaCheckout_Click(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not IsAddressEditorActionAllowed(sender) Then Return
    SetCheckoutStep("checkout")
    ApplyCheckoutStepUi()
End Sub

   Protected Sub btnModDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnModDest.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return

    Dim utentiId As Integer = GetUtentiIdSafe(0)
    If utentiId <= 0 Then Exit Sub

    Dim idSel As Integer = 0
    Integer.TryParse(If(LstScegliIndirizzo IsNot Nothing, LstScegliIndirizzo.SelectedValue, "0"), idSel)
    If idSel <= 0 Then Exit Sub

    Try
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()

            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                cmd.CommandType = CommandType.Text

                ' Se predefinito, resetto gli altri
                If CHKPREDEFINITO.Checked Then
                    cmd.CommandText = "UPDATE utentiindirizzi SET Predefinito=0 WHERE UtenteId=@UtentiId"
                    cmd.Parameters.Clear()
                    cmd.Parameters.AddWithValue("@UtentiId", utentiId)
                    cmd.ExecuteNonQuery()
                End If

                ' UPDATE parametrico corretto
                cmd.CommandText =
                    "UPDATE utentiindirizzi SET " &
                    "RAGIONESOCIALEA=@ragioneSocialeA, " &
                    "NOMEA=@nomeA, " &
                    "INDIRIZZOA=@indirizzo2, " &
                    "CAPA=@cap2, " &
                    "CITTAA=@citta, " &
                    "PROVINCIAA=@provincia, " &
                    "NOTE=@note, " &
                    "ZONA=@zona, " &
                    "TELEFONOA=@telefono2, " &
                    "PREDEFINITO=@predefinito " &
                    "WHERE Id=@Id AND UtenteId=@UtentiId"

                cmd.Parameters.Clear()
                cmd.Parameters.AddWithValue("@UtentiId", utentiId)
                cmd.Parameters.AddWithValue("@Id", idSel)

                ' NOTA: niente Replace("'", "''") con query parametrizzate
                cmd.Parameters.AddWithValue("@ragioneSocialeA", (If(tbRagioneSocialeA.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@nomeA", (If(tbNomeA.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@indirizzo2", (If(tbIndirizzo2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@cap2", (If(tbCap2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@citta", (If(getDdlCittaValue(Me.ddlCitta2), "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@provincia", (If(tbProvincia2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@note", (If(tbNote.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@telefono2", (If(tbTelefono2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@zona", (If(tbZona.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@predefinito", If(CHKPREDEFINITO.Checked, 1, 0))

                cmd.ExecuteNonQuery()

                ' Se non Ã¨ predefinito, garantisco che esista almeno 1 predefinito
                If Not CHKPREDEFINITO.Checked Then
                    cmd.CommandText = "UPDATE utentiindirizzi SET Predefinito=1 WHERE UtenteId=@UtentiId ORDER BY Id DESC LIMIT 1"
                    cmd.Parameters.Clear()
                    cmd.Parameters.AddWithValue("@UtentiId", utentiId)
                    cmd.ExecuteNonQuery()
                End If

            End Using
        End Using

        clear_destinazione_alternativa()

        Me.RFRagioneSocialeA.Enabled = False
        Me.RFIndirizzo2.Enabled = False
        Me.RFCitta2.Enabled = False
        Me.RFProvincia2.Enabled = False
        Me.RFCap2.Enabled = False
        Me.RFTelefono2.Enabled = False

    Catch ex As Exception
        LogEx(ex, "btnModDest_Click")
    End Try

End Sub
	
    Protected Sub btnSalvaDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnSalvaDest.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return

    Dim utentiId As Integer = GetUtentiIdSafe(0)
    If utentiId <= 0 Then Exit Sub

    Try
        ' (coerente con Page_Load: se loggato aggiorno tab)
        FillTableInfo()

        Dim setAsPredef As Boolean = False
        If CHKPREDEFINITO.Checked Then
            setAsPredef = True
        ElseIf LstScegliIndirizzo Is Nothing OrElse LstScegliIndirizzo.Items.Count = 0 Then
            setAsPredef = True
        End If

        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()

            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                cmd.CommandType = CommandType.Text
                cmd.Parameters.Clear()

                If setAsPredef Then
                    cmd.CommandText = "UPDATE utentiindirizzi SET Predefinito=0 WHERE UtenteId=@UtentiId"
                    cmd.Parameters.AddWithValue("@UtentiId", utentiId)
                    cmd.ExecuteNonQuery()
                    cmd.Parameters.Clear()
                End If

                cmd.CommandText =
                    "INSERT INTO utentiindirizzi " &
                    "(UTENTEID, RAGIONESOCIALEA, NOMEA, INDIRIZZOA, CAPA, CITTAA, PROVINCIAA, NOTE, TELEFONOA, ZONA, PREDEFINITO) " &
                    "VALUES " &
                    "(@utentiId, @ragioneSocialeA, @nomeA, @indirizzo2, @cap2, @citta, @provincia, @note, @telefono2, @zona, @predefinito)"

                cmd.Parameters.AddWithValue("@utentiId", utentiId)

                ' NOTA: niente Replace("'", "''") con query parametrizzate
                cmd.Parameters.AddWithValue("@ragioneSocialeA", (If(tbRagioneSocialeA.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@nomeA", (If(tbNomeA.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@indirizzo2", (If(tbIndirizzo2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@cap2", (If(tbCap2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@citta", (If(getDdlCittaValue(Me.ddlCitta2), "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@provincia", (If(tbProvincia2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@note", (If(tbNote.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@telefono2", (If(tbTelefono2.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@zona", (If(tbZona.Text, "")).ToUpperInvariant())
                cmd.Parameters.AddWithValue("@predefinito", If(setAsPredef, 1, 0))

                cmd.ExecuteNonQuery()

            End Using
        End Using

        clear_destinazione_alternativa()

        Me.RFRagioneSocialeA.Enabled = False
        Me.RFIndirizzo2.Enabled = False
        Me.RFCitta2.Enabled = False
        Me.RFProvincia2.Enabled = False
        Me.RFCap2.Enabled = False
        Me.RFTelefono2.Enabled = False

    Catch ex As Exception
        LogEx(ex, "btnSalvaDest_Click")
    End Try

End Sub

    Protected Sub btnElimDest_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btnElimDest.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return

    If LstScegliIndirizzo Is Nothing OrElse LstScegliIndirizzo.Items.Count <= 1 Then Exit Sub

    Dim idSel As Integer = 0
    Integer.TryParse(LstScegliIndirizzo.SelectedValue, idSel)
    If idSel <= 0 Then Exit Sub

    Dim utentiId As Integer = GetUtentiIdSafe(0)
    If utentiId <= 0 Then Exit Sub

    Try
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()

            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                cmd.CommandType = CommandType.Text

                ' 1) Leggo se l'indirizzo Ã¨ predefinito
                cmd.CommandText = "SELECT Predefinito FROM utentiindirizzi WHERE Id=@id AND UtenteId=@UtentiId LIMIT 1"
                cmd.Parameters.Clear()
                cmd.Parameters.AddWithValue("@id", idSel)
                cmd.Parameters.AddWithValue("@UtentiId", utentiId)

                Dim predefinito As Integer = 0
                Dim obj As Object = cmd.ExecuteScalar()
                If obj IsNot Nothing AndAlso obj IsNot DBNull.Value Then
                    Integer.TryParse(obj.ToString(), predefinito)
                End If

                ' 2) Cancello
                cmd.CommandText = "DELETE FROM utentiindirizzi WHERE Id=@id AND UtenteId=@UtentiId"
                cmd.Parameters.Clear()
                cmd.Parameters.AddWithValue("@id", idSel)
                cmd.Parameters.AddWithValue("@UtentiId", utentiId)
                cmd.ExecuteNonQuery()

                ' 3) Se ho cancellato il predefinito, imposto predefinito l'ultimo rimasto
                If predefinito = 1 Then
                    cmd.CommandText = "UPDATE utentiindirizzi SET Predefinito=1 WHERE UtenteId=@UtentiId ORDER BY Id DESC LIMIT 1"
                    cmd.Parameters.Clear()
                    cmd.Parameters.AddWithValue("@UtentiId", utentiId)
                    cmd.ExecuteNonQuery()
                End If

            End Using
        End Using

        clear_destinazione_alternativa()

        Me.RFRagioneSocialeA.Enabled = False
        Me.RFIndirizzo2.Enabled = False
        Me.RFCitta2.Enabled = False
        Me.RFProvincia2.Enabled = False
        Me.RFCap2.Enabled = False
        Me.RFTelefono2.Enabled = False

    Catch ex As Exception
        LogEx(ex, "btnElimDest_Click")
    End Try

End Sub

    'Mi permette di leggere dal vettore l'IVA impostata per il Vettori
    Function IvaVettore(ByVal idVettore As Integer) As Double
        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim dr As MySqlDataReader
        Dim temp_iva As Double = 0

        conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Try
        conn.Open()

        cmd.Connection = conn
        cmd.CommandType = CommandType.Text
        cmd.CommandText = "SELECT vettori.*, iva.Valore FROM vettori LEFT JOIN iva ON vettori.iva=iva.id WHERE vettori.id= @IdVettore"
		cmd.Parameters.AddWithValue("@IdVettore",idVettore)
        dr = cmd.ExecuteReader()
        dr.Read()

        If dr.HasRows = True Then
            temp_iva = dr.Item("Valore")
        End If

        dr.Close()
        Finally
            conn.Close()
        End Try

        Return temp_iva
    End Function

    Function preleva_ValoreIva(ByVal idIva As Integer) As Double
        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim dr As MySqlDataReader
        Dim temp_iva As Double = 0

        conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        Try
        conn.Open()

        cmd.Connection = conn
        cmd.CommandType = CommandType.Text

        If idIva = -1 Then
            cmd.CommandText = "SELECT iva.Valore FROM ivadefault INNER JOIN iva ON ivadefault.IvaVId=iva.id WHERE CURDATE() BETWEEN dal AND al"
        Else
			cmd.Parameters.AddWithValue("@idIva",idIva)
            cmd.CommandText = "SELECT iva.Valore FROM iva WHERE iva.id=@idIva"
        End If


        dr = cmd.ExecuteReader()
        dr.Read()

        If dr.HasRows = True Then
            temp_iva = dr.Item("Valore")
        End If

        dr.Close()
        Finally
            conn.Close()
        End Try

        Return temp_iva
    End Function

    Function preleva_IdIva(ByVal idIva As Integer) As Integer
        Dim conn As New MySqlConnection
        Dim cmd As New MySqlCommand
        Dim dr As MySqlDataReader
        Dim risultato As Integer = 0

        If idIva = -1 Then
            conn.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
            Try
            conn.Open()

            cmd.Connection = conn
            cmd.CommandType = CommandType.Text

            cmd.CommandText = "SELECT IvaVid FROM ivadefault INNER JOIN iva ON ivadefault.IvaVId=iva.id WHERE CURDATE() BETWEEN dal AND al"

            dr = cmd.ExecuteReader()
            dr.Read()

            If dr.HasRows = True Then
                risultato = dr.Item("IvaVid")
            End If

            dr.Close()
            Finally
                conn.Close()
            End Try
        Else
            risultato = idIva
        End If

        Return risultato
    End Function

	
    Protected Sub Repeater1_ItemCommand(ByVal sender As Object, ByVal e As RepeaterCommandEventArgs) Handles Repeater1.ItemCommand
        If Not IsAddressEditorActionAllowed(sender) Then Return
		If e.CommandName = "Aggiorna" Then
            btAggiorna_Click(sender, e)
        End If

    End Sub

    ' CART-REMOVE-NAMES-1A: nome dei controlli di riga = azione + prodotto (+ variante, se c'e), come il carrello laterale;
    ' ripiego sul testo generico se la descrizione e vuota. Testo grezzo: i controlli server (TextBox, Button) lo codificano
    ' da soli; l'HTML letterale passa da CartRowLabelAttr / CartRowLabelText.
    Public Shared Function BuildCartRowLabel(ByVal action As String, ByVal description As Object, ByVal size As Object,
                                             ByVal color As Object, ByVal fallback As String) As String
        Dim name As String = CompactCartLabelPart(description)
        Dim variantText As String = CompactCartLabelPart(CompactCartLabelPart(size) & " " & CompactCartLabelPart(color))
        Dim label As String = If(name.Length = 0, fallback, action & " " & name)
        Return If(variantText.Length = 0, label, label & ", " & variantText)
    End Function

    Private Shared Function CompactCartLabelPart(ByVal value As Object) As String
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return String.Empty
        Return Regex.Replace(Convert.ToString(value), "\s+", " ").Trim()
    End Function

    Public Function CartRowLabelAttr(ByVal action As String, ByVal description As Object, ByVal size As Object,
                                     ByVal color As Object, ByVal fallback As String) As String
        Return HttpUtility.HtmlAttributeEncode(BuildCartRowLabel(action, description, size, color, fallback))
    End Function

    Public Function CartRowLabelText(ByVal action As String, ByVal description As Object, ByVal size As Object,
                                     ByVal color As Object, ByVal fallback As String) As String
        Return HttpUtility.HtmlEncode(BuildCartRowLabel(action, description, size, color, fallback))
    End Function

    Public Function BuildRemoveCartActionValue(ByVal rowIdObj As Object,
                                               ByVal surface As String) As String
        Dim rowId As Integer = SafeInt(rowIdObj, 0)
        If rowId <= 0 Then Return String.Empty
        Dim safeSurface As String = If(String.Equals(surface, "free", StringComparison.Ordinal), "free", "standard")
        Dim payload As String = CartMutationIdempotencyService.BuildRemoveRowPayload(rowId)
        Dim requestId As String = CartMutationIdempotencyService.GetOrCreateProgressiveRequestId(
            HttpContext.Current,
            "cart-remove:page:" & safeSurface & ":" & rowId.ToString(CultureInfo.InvariantCulture),
            "cart-remove-row",
            payload)
        Return HttpUtility.HtmlAttributeEncode(
            CartMutationIdempotencyService.BuildNativeRemoveRowActionValue(rowId, requestId))
    End Function

    Private Sub RenderClearCartAction()
        If litClearCartAction Is Nothing Then Return
        Dim payload As String = CartMutationIdempotencyService.BuildClearCartPayload()
        Dim requestId As String = CartMutationIdempotencyService.GetOrCreateProgressiveRequestId(
            HttpContext.Current, "cart-clear:page", "cart-clear", payload)
        Dim value As String = HttpUtility.HtmlAttributeEncode(
            CartMutationIdempotencyService.BuildNativeClearCartActionValue(requestId))
        Dim disabledAttributes As String = If(btSvuota IsNot Nothing AndAlso Not btSvuota.Enabled,
                                              " disabled=""disabled"" aria-disabled=""true""",
                                              String.Empty)
        litClearCartAction.Text = "<button type=""submit"" form=""ksNativeCartForm"" name=""ksCartAction"" value=""" &
            value & """ class=""tf-btn btn-gray""" & disabledAttributes & ">Svuota Carrello</button>"
    End Sub

    Protected Sub gvArticoliGratis_ItemCommand(ByVal sender As Object, ByVal e As RepeaterCommandEventArgs) Handles gvArticoliGratis.ItemCommand
        If Not IsAddressEditorActionAllowed(sender) Then Return
        If e.CommandName = "Aggiorna" Then
            btAggiorna_Click(sender, e)
        End If

    End Sub

    Protected Sub TB_BuonoSconto_TextChanged(ByVal sender As Object, ByVal e As System.EventArgs) Handles TB_BuonoSconto.TextChanged
    If Not IsAddressEditorActionAllowed(sender) Then Return

    Dim codice As String = If(TB_BuonoSconto.Text, "").Trim()
    If codice.Length <= 0 Then Exit Sub

    ' Recupero valori Session in modo sicuro (mantengo le stesse chiavi che usi nel codice attuale)
    Dim aziendaId As Integer = 0
    If Session("AziendaID") IsNot Nothing Then Integer.TryParse(Session("AziendaID").ToString(), aziendaId)

    Dim utenteId As Integer = GetUtentiIdSafe(0)
    If Session("UtentiId") IsNot Nothing Then Integer.TryParse(Session("UtentiId").ToString(), utenteId)

    Dim listino As String = GetListinoSafeString("")

    Dim totaleMerce As Double = 0
    If Session("TotaleMerce") IsNot Nothing Then
        Double.TryParse(Session("TotaleMerce").ToString(), NumberStyles.Any, CultureInfo.GetCultureInfo("it-IT"), totaleMerce)
    End If

    ' Verifica applicabilitÃ 
    Dim ok As Integer = VerificaBuonoSconto(listaArticoliInCarrello(), codice, aziendaId, listino, utenteId, totaleMerce)

    If ok <> 0 Then

        Dim idBuono As Integer = 0

        ' FIX: connessione/command in Using, niente DataReader per un singolo ID
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString),
              cmd As New MySqlCommand("SELECT id FROM buoni_sconti WHERE buonoSconto=@CodiceBuonoSconto LIMIT 1", conn)

            cmd.Parameters.AddWithValue("@CodiceBuonoSconto", codice)

            conn.Open()
            Dim obj As Object = cmd.ExecuteScalar()

            If obj IsNot Nothing AndAlso obj IsNot DBNull.Value Then
                Integer.TryParse(obj.ToString(), idBuono)
            End If
        End Using

        If idBuono > 0 Then
            Session("BuonoSconto_id") = idBuono

            TB_BuonoSconto.Enabled = False

            checkOKBuonoSconto.Visible = True
            checkNOBuonoSconto.Visible = False

            'Descrizione convalida Codice Sconto
            lblBuonoScontoConvalida.Text = "Buono Sconto Applicato"
            lblBuonoScontoConvalida.ForeColor = Drawing.Color.Green
            lblBuonoScontoConvalida.Font.Size = 8

            'Nascondo il pulsante Applica Codice Sconto
            BT_ApplicaBuonoSconto.Enabled = False

            'Visualizzo pulsante di cancellazione BuonoSconto
            LB_CancelBuonoSconto.Visible = True
        Else
            ' Caso raro: Verifica ok ma record non trovato => tratto come non valido
            Session("BuonoSconto_id") = Nothing

            TB_BuonoSconto.Enabled = True
            lblBuonoSconto.Text = FormatCurrencyIt(0D)
            lblBuonoScontoIVA.Text = FormatCurrencyIt(0D)

            checkOKBuonoSconto.Visible = False
            checkNOBuonoSconto.Visible = True

            lblBuonoScontoConvalida.Text = "Buono Sconto non valido"
            lblBuonoScontoConvalida.ForeColor = Drawing.Color.Red
            lblBuonoScontoConvalida.Font.Size = 8

            BT_ApplicaBuonoSconto.Enabled = True
            LB_CancelBuonoSconto.Visible = False
        End If

    Else
        Session("BuonoSconto_id") = Nothing

        TB_BuonoSconto.Enabled = True
        lblBuonoSconto.Text = FormatCurrencyIt(0D)
        lblBuonoScontoIVA.Text = FormatCurrencyIt(0D)

        checkOKBuonoSconto.Visible = False
        checkNOBuonoSconto.Visible = True

        lblBuonoScontoConvalida.Text = "Buono Sconto non valido"
        lblBuonoScontoConvalida.ForeColor = Drawing.Color.Red
        lblBuonoScontoConvalida.Font.Size = 8

        BT_ApplicaBuonoSconto.Enabled = True
        LB_CancelBuonoSconto.Visible = False
    End If

    SyncCouponUiState()

    End Sub


    Public Function listaArticoliInCarrello() As String
    Dim stringa As String = ""
    Dim owner As CartStorefrontOwnerScope = CartStorefrontOwnerContext.Resolve(HttpContext.Current)
    If owner Is Nothing Then Return stringa
    Dim LoginId As Integer = owner.LoginId
    Dim SessionID As String = owner.SessionId
    Dim listino As String = owner.Listino.ToString(CultureInfo.InvariantCulture)

    Dim whereUserId As String = ""

    Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString),
          cmd As New MySqlCommand()

        cmd.Connection = conn

        Dim Sqlstring As String = "SELECT vcarrello.*, articoli.SpedizioneGratis_Listini, articoli.SpedizioneGratis_Data_Inizio, articoli.SpedizioneGratis_Data_Fine, taglie.descrizione as taglia, colori.descrizione as colore FROM vcarrello"
        Sqlstring &= " LEFT OUTER JOIN articoli ON vcarrello.ArticoliId = articoli.id"
        Sqlstring &= " LEFT OUTER JOIN articoli_tagliecolori ON vcarrello.TCid = articoli_tagliecolori.id"
        Sqlstring &= " LEFT OUTER JOIN taglie ON articoli_tagliecolori.tagliaid = taglie.id"
        Sqlstring &= " LEFT OUTER JOIN colori ON articoli_tagliecolori.coloreid = colori.id"

        If LoginId = 0 Then
            cmd.Parameters.AddWithValue("@SessionId", SessionID)
            whereUserId = "(COALESCE(LoginId,0)<=0 AND SessionId=@SessionId)"
        Else
            cmd.Parameters.AddWithValue("@LoginId", LoginId)
            whereUserId = "(LoginId=@LoginId)"
        End If

        cmd.Parameters.AddWithValue("@Listino", listino)

        Dim query As String =
            Sqlstring & " WHERE " & whereUserId &
            " AND (articoli.SpedizioneGratis_Listini = '' " &
            " OR (articoli.SpedizioneGratis_Listini <> '' AND (" &
            "     SpedizioneGratis_Listini NOT LIKE CONCAT('%', @Listino, ';%') " &
            "     OR SpedizioneGratis_Data_Fine < CURDATE() " &
            "     OR (SpedizioneGratis_Listini LIKE CONCAT('%', @Listino, ';%') AND SpedizioneGratis_Data_Inizio <= CURDATE() AND (SpedizioneGratis_Data_Fine >= CURDATE() OR SpedizioneGratis_Data_Fine IS NULL))" &
            " ))) ORDER BY vcarrello.id"

        cmd.CommandText = query

        conn.Open()

        Using dr As MySqlDataReader = cmd.ExecuteReader()
            While dr.Read()
                Dim artId As String = ""
                If Not IsDBNull(dr("articoliid")) Then
                    artId = dr("articoliid").ToString()
                End If

                If artId <> "" Then
                    If stringa.Trim().Length = 0 Then
                        stringa = artId
                    Else
                        stringa &= "," & artId
                    End If
                End If
            End While
        End Using

    End Using

    Return stringa
End Function


Public Function VerificaBuonoSconto(ByVal articoli As String, ByVal buonosconto As String, ByVal azienda As Integer, ByVal listino As String, ByVal utenteid As Integer, ByVal totaleMerceCarrello As Double) As Integer
    Dim retval As Integer = 0

    Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString),
          cmd As New MySqlCommand()

        cmd.Connection = conn
        conn.Open()

        ' 1) Verifica utilizzo giÃ  avvenuto (documenti)
        cmd.Parameters.Clear()
        cmd.CommandText = "SELECT id FROM documenti WHERE codicebuonosconto=@buonoSconto AND utentiid=@utenteid LIMIT 1"
        cmd.Parameters.AddWithValue("@buonoSconto", buonosconto)
        cmd.Parameters.AddWithValue("@utenteid", utenteid)

        Dim objUso As Object = cmd.ExecuteScalar()
        Dim verificaUtilizzoBuonoSconto As Integer = 0
        If objUso IsNot Nothing AndAlso objUso IsNot DBNull.Value Then
            Integer.TryParse(objUso.ToString(), verificaUtilizzoBuonoSconto)
        End If

        If verificaUtilizzoBuonoSconto <> 0 AndAlso getUtilizzoBuonoSconto(buonosconto, azienda) = 1 Then
            Return 0
        End If

        ' 2) Recupero sSql da buoni_sconti (ATTENZIONE: Ã¨ SQL salvato nel DB; lo uso come da logica esistente)
        cmd.Parameters.Clear()
        cmd.CommandText =
            "SELECT sSql FROM Buoni_Sconti " &
            "WHERE buonosconto=@buonoSconto AND idAzienda=@azienda " &
            "AND ListaListini LIKE CONCAT('%,', @listino, ',%') " &
            "AND (listautentiid=',' OR listautentiid LIKE CONCAT('%,', @utenteid, ',%')) " &
            "AND sogliaprezzo<=@totaleMerceCarrello " &
            "AND CURDATE() BETWEEN datainizio AND datafine " &
            "LIMIT 1"

        cmd.Parameters.AddWithValue("@buonoSconto", buonosconto)
        cmd.Parameters.AddWithValue("@azienda", azienda)
        cmd.Parameters.AddWithValue("@listino", listino)
        cmd.Parameters.AddWithValue("@utenteid", utenteid)
        cmd.Parameters.AddWithValue("@totaleMerceCarrello", CDec(totaleMerceCarrello))

        Dim tQueryObj As Object = cmd.ExecuteScalar()
        Dim tQuery As String = ""
        If tQueryObj IsNot Nothing AndAlso tQueryObj IsNot DBNull.Value Then
            tQuery = tQueryObj.ToString()
        End If

        If tQuery.Trim() <> "" Then
            ' Creo IN(...) parametrico a partire da "articoli" (lista ID)
            Dim ids As New List(Of Integer)
            If articoli IsNot Nothing Then
                For Each part As String In articoli.Split(","c)
                    Dim n As Integer
                    If Integer.TryParse(part.Trim(), n) Then
                        ids.Add(n)
                    End If
                Next
            End If

            If ids.Count = 0 Then
                Return 0
            End If

            Dim inParts As New List(Of String)
            cmd.Parameters.Clear()

            For i As Integer = 0 To ids.Count - 1
                Dim pName As String = "@id" & i.ToString()
                inParts.Add(pName)
                cmd.Parameters.AddWithValue(pName, ids(i))
            Next

            ' tQuery Ã¨ una subquery SQL salvata nel DB (logica originale)
            cmd.CommandText =
                "SELECT CASE WHEN COUNT(articoli.id)>0 THEN 1 ELSE 0 END AS Trovato " &
                "FROM articoli INNER JOIN (" & tQuery & ") AS Test ON articoli.id=Test.id " &
                "WHERE Test.id IN (" & String.Join(",", inParts) & ")"

            Dim foundObj As Object = cmd.ExecuteScalar()
            If foundObj IsNot Nothing AndAlso foundObj IsNot DBNull.Value Then
                Dim n As Integer = 0
                Integer.TryParse(foundObj.ToString(), n)
                retval = n
            Else
                retval = 0
            End If
        End If

    End Using

    Return retval
End Function


Public Function controllaValiditaBuonoSconto(ByVal codiceBuono As String, Optional ByVal idAzienda As Integer = 0, Optional ByVal idArticolo As Integer = -1, Optional ByVal idUtente As Integer = -1, Optional ByVal idTipoUtente As Integer = -1, Optional ByVal idListinoUtente As Integer = -1) As Integer
    Dim operatoreLogico As String = ""
    Dim tipoOperatoreLogico As Integer = 0

    ' Inizializzo a -1 per rispettare la logica dei controlli " > -1 "
    Dim idMarca As Integer = -1
    Dim idSettore As Integer = -1
    Dim idCategoria As Integer = -1
    Dim idTipologia As Integer = -1
    Dim idGruppo As Integer = -1
    Dim idSottoGruppo As Integer = -1

    Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString),
          cmd As New MySqlCommand()

        cmd.Connection = conn
        conn.Open()

        If idArticolo > -1 Then
            cmd.Parameters.Clear()
            cmd.CommandText = "SELECT * FROM articoli WHERE id=@idArticolo"
            cmd.Parameters.AddWithValue("@idArticolo", idArticolo)

            Using dr As MySqlDataReader = cmd.ExecuteReader()
                If dr.HasRows Then
                    dr.Read()
                    If Not IsDBNull(dr("MarcheId")) Then idMarca = Convert.ToInt32(dr("MarcheId"))
                    If Not IsDBNull(dr("SettoriId")) Then idSettore = Convert.ToInt32(dr("SettoriId"))
                    If Not IsDBNull(dr("CategorieId")) Then idCategoria = Convert.ToInt32(dr("CategorieId"))
                    If Not IsDBNull(dr("TipologieId")) Then idTipologia = Convert.ToInt32(dr("TipologieId"))
                    If Not IsDBNull(dr("GruppiId")) Then idGruppo = Convert.ToInt32(dr("GruppiId"))
                    If Not IsDBNull(dr("SottogruppiId")) Then idSottoGruppo = Convert.ToInt32(dr("SottogruppiId"))
                End If
            End Using
        End If

        ' Operatore logico
        cmd.Parameters.Clear()
        cmd.CommandText = "SELECT operatoreLogico FROM buoni_sconti WHERE (buonoSconto=@buonoSconto) AND (idAzienda=@idAzienda) LIMIT 1"
        cmd.Parameters.AddWithValue("@buonoSconto", codiceBuono)
        cmd.Parameters.AddWithValue("@idAzienda", idAzienda)

        Dim opObj As Object = cmd.ExecuteScalar()
        If opObj IsNot Nothing AndAlso opObj IsNot DBNull.Value Then
            Integer.TryParse(opObj.ToString(), tipoOperatoreLogico)
        End If

        If tipoOperatoreLogico = 1 Then
            operatoreLogico = " OR "
        Else
            operatoreLogico = " AND "
        End If

        ' Creo il filtro
        Dim where As String = " WHERE ("
        Dim hasAny As Boolean = False

        cmd.Parameters.Clear()
        cmd.Parameters.AddWithValue("@codiceBuono", "")
        cmd.Parameters.AddWithValue("@id", "")

        If idMarca > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidMarca(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idMarca
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idSettore > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidSettore(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idSettore
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idCategoria > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidCategoria(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idCategoria
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idTipologia > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidTipologia(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idTipologia
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idGruppo > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidGruppo(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idGruppo
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idSottoGruppo > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidSottogruppo(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idSottoGruppo
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idArticolo > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidArticolo(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idArticolo
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idUtente > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidUtente(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idUtente
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idTipoUtente > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidTipoUtente(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idTipoUtente
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If idListinoUtente > -1 Then
            cmd.CommandText = "SELECT buoniscontiperidListinoUtente(@codiceBuono,@id)"
            cmd.Parameters("@codiceBuono").Value = codiceBuono
            cmd.Parameters("@id").Value = idListinoUtente
            If hasAny Then where &= operatoreLogico
            where &= cmd.ExecuteScalar().ToString()
            hasAny = True
        End If

        If Not hasAny Then
            where &= "1=1"
        End If

        where &= ")"

        ' Utilizzo
        cmd.CommandText = "SELECT BuoniScontiPerUtilizzo(@codiceBuono,@idUtente,@idAzienda)"
        cmd.Parameters("@codiceBuono").Value = codiceBuono

        Dim utId As Integer = GetUtentiIdSafe(0)

        If cmd.Parameters.Contains("@idUtente") Then
        cmd.Parameters("@idUtente").Value = utId
        Else
        cmd.Parameters.AddWithValue("@idUtente", utId)
        End If

        where &= " AND " & cmd.ExecuteScalar().ToString()

        ' Soglia prezzo
        cmd.CommandText = "SELECT BuoniScontiPerSogliaPrezzo(@codiceBuono,@totaleCarrello)"
        cmd.Parameters("@codiceBuono").Value = codiceBuono

        Dim totaleCarrelloVal As Double = SafeMoney(lblTotale.Text, 0)

        If cmd.Parameters.Contains("@totaleCarrello") Then
        cmd.Parameters("@totaleCarrello").Value = totaleCarrelloVal
        Else
        cmd.Parameters.AddWithValue("@totaleCarrello", totaleCarrelloVal)
        End If

        where &= " AND " & cmd.ExecuteScalar().ToString()

        ' Query finale
        cmd.CommandText = "SELECT COUNT(*) FROM buoni_sconti" & where & " AND ((buonoSconto=@codiceBuono) AND (idAzienda=@idAzienda))"
        Dim risultato As Integer = 0

        Dim resObj As Object = cmd.ExecuteScalar()
        If resObj IsNot Nothing AndAlso resObj IsNot DBNull.Value Then
            Integer.TryParse(resObj.ToString(), risultato)
        End If

        If risultato > 0 Then
            Return 1
        Else
            Return 0
        End If

    End Using
End Function


Protected Sub GV_BuoniSconti_RowCommand(ByVal sender As Object, ByVal e As System.Web.UI.WebControls.GridViewCommandEventArgs) Handles GV_BuoniSconti.RowCommand
    If Not GuardCartSessionForSensitiveAction() Then Return
    If Not IsAddressEditorActionAllowed(sender) Then Return
    If e.CommandName = "CancellaBuonoSconto" Then
        Session("BuonoSconto_id") = Nothing
        TB_BuonoSconto.Text = ""
        lblBuonoScontoConvalida.Text = ""
        BT_ApplicaBuonoSconto.Enabled = True
        SyncCouponUiState()
    End If
End Sub


'Funzione che restituisce 1 se il buono puÃ² essere utilizzato solo una volta, 0 nel caso il buono possa essere utilizzato piÃ¹ volte
Function getUtilizzoBuonoSconto(ByVal codiceBuonoSconto As String, ByVal idAzienda As Integer) As Integer
    Dim UtilizzaSoloUnaVolta As Integer = 0
    Dim paramsSelect As New Dictionary(Of String, String)
    paramsSelect.Add("codiceBuono", codiceBuonoSconto)
    paramsSelect.Add("idAzienda", idAzienda)

    Dim dr As MySqlDataReader = ExecuteQueryGetDataReader("UtilizzaSoloUnaVolta", "buoni_sconti", "(buonoSconto=@codiceBuono) AND (idAzienda=@idAzienda)", paramsSelect)

    If dr IsNot Nothing Then
        Try
            If dr.HasRows Then
                dr.Read()
                If Not IsDBNull(dr("UtilizzaSoloUnaVolta")) Then
                    UtilizzaSoloUnaVolta = Convert.ToInt32(dr("UtilizzaSoloUnaVolta"))
                End If
            End If
        Finally
            dr.Close()
        End Try
    End If

    Return UtilizzaSoloUnaVolta
End Function


Function getBuonoScontoCodice(ByVal idBuonoSconto As Integer) As String
    Dim codiceBuonoSconto As String = ""
    Dim paramsSelect As New Dictionary(Of String, String)
    paramsSelect.Add("@IdBuonoScorto", idBuonoSconto)

    Dim dr As MySqlDataReader = ExecuteQueryGetDataReader("buonoSconto", "buoni_sconti", "id=@IdBuonoScorto", paramsSelect)

    If dr IsNot Nothing Then
        Try
            If dr.HasRows Then
                dr.Read()
                If Not IsDBNull(dr("buonoSconto")) Then
                    codiceBuonoSconto = dr("buonoSconto").ToString()
                End If
            End If
        Finally
            dr.Close()
        End Try
    End If

    Return codiceBuonoSconto
End Function


Protected Sub btContinua_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btContinua.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return
    SafeRedirectLocal(ResolveContinueShoppingUrl())
End Sub


Protected Sub btAggiorna_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btAggiorna.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return
    Session.Remove(CartRecoveryCodeKey)
    Session.Remove(CartRecoveryCreatedUtcKey)
    Dim requests As List(Of CartQuantityMutationRequest) = Nothing
    If Not TryBuildCartQuantityMutationRequests(requests) OrElse requests.Count = 0 Then
        Response.Redirect("carrello.aspx")
        Return
    End If
    Dim payload As String = CartMutationIdempotencyService.BuildSetRowsQuantityPayload(requests)
    Dim requestId As String = String.Empty
    If String.IsNullOrEmpty(payload) OrElse
       Not CartMutationIdempotencyService.NormalizeRequestId(
           Convert.ToString(ViewState(CART_UPDATE_REQUEST_VIEWSTATE_KEY), CultureInfo.InvariantCulture), requestId) Then
        StoreCartUpdateIntentError()
        Response.Redirect("carrello.aspx")
        Return
    End If

    Const operationType As String = "cart-set-batch"
    Dim decision As CartMutationIntentDecision = CartMutationIdempotencyService.RegisterIntent(
        HttpContext.Current, requestId, operationType, payload)
    If decision = CartMutationIntentDecision.Accepted OrElse decision = CartMutationIntentDecision.Pending Then
        decision = CartMutationIdempotencyService.BeginIntent(HttpContext.Current, requestId, operationType, payload)
    End If
    If decision = CartMutationIntentDecision.Accepted Then
        Dim quantityRecoveryCode As String = GetQuantityUpdateRecoveryCode(requests)
        Dim result As CartPriceRevalidationResult = Nothing
        Try
            result = Aggiorna_Prezzi_Carrello(requests)
        Catch ex As Exception
            ' The transaction may already have committed. Never release this intent
            ' for another mutation when the outcome is not certain.
            CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current)
            StoreCartUpdateIntentError()
            Response.Redirect("carrello.aspx")
            Return
        End Try
        If result IsNot Nothing AndAlso Not result.HasBlockingError AndAlso
           Not result.HasTechnicalError AndAlso Not result.HasCommercialRuleError Then
            CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
            If result.HasChanges Then quantityRecoveryCode = "cart_updated"
            StoreQuantityUpdateRecovery(quantityRecoveryCode)
        ElseIf CartMutationIdempotencyService.RegisterIntent(HttpContext.Current, requestId, operationType, payload) <>
               CartMutationIntentDecision.Indeterminate Then
            CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
            If result Is Nothing Then StoreCartUpdateIntentError()
        End If
    ElseIf decision <> CartMutationIntentDecision.Completed Then
        StoreCartUpdateIntentError()
    Else
        StoreQuantityUpdateRecovery("cart_already_updated")
    End If

    ' Session("Click_AggiornaCarrello") = 1 
    Response.Redirect("carrello.aspx")
End Sub

Private Function GetQuantityUpdateRecoveryCode(ByVal requests As IList(Of CartQuantityMutationRequest)) As String
    ' Presentation only: compare targets with the existing owner-scoped read model.
    ' An unavailable snapshot must not turn into a claim of a completed change.
    Try
        Dim cart As CartAuthoritativeReadModel = CartAuthoritativeReadModel.GetCurrent(HttpContext.Current)
        If Not cart.HasOwner OrElse Not cart.LoadSucceeded Then Return String.Empty
        Dim items As DataTable = cart.GetAllItems()
        Dim changed As Boolean = False
        For Each request As CartQuantityMutationRequest In requests
            Dim found As Boolean = False
            For Each row As DataRow In items.Rows
                If Convert.ToInt32(row("ID"), CultureInfo.InvariantCulture) <> request.CartRowId Then Continue For
                changed = changed OrElse Convert.ToDecimal(row("Qnt"), CultureInfo.InvariantCulture) <> request.Quantity
                found = True
                Exit For
            Next
            If Not found Then Return String.Empty
        Next
        Return If(changed, "cart_updated", "cart_already_updated")
    Catch
        Return String.Empty
    End Try
End Function

Private Sub StoreQuantityUpdateRecovery(ByVal code As String)
    If code <> "cart_updated" AndAlso code <> "cart_already_updated" Then Return
    Session(CartRecoveryCodeKey) = code
    Session(CartRecoveryCreatedUtcKey) = DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)
End Sub


Protected Sub LB_CancelBuonoSconto_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles LB_CancelBuonoSconto.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return
    Session("BuonoSconto_id") = Nothing
    TB_BuonoSconto.Text = ""
    lblBuonoScontoConvalida.Text = ""
    BT_ApplicaBuonoSconto.Enabled = True
    LB_CancelBuonoSconto.Visible = False
    SyncCouponUiState()
End Sub


Protected Sub btSalvaPreventivo_click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btSalvaPreventivo.Click
    If Not IsAddressEditorActionAllowed(sender) Then Return
    If Not ValidateOrderNotesLength() Then Return
    Me.PnlDestinazione.Visible = False

    Aggiorna_Prezzi_Carrello()
    If _cartPriceRevalidationBlockedThisRequest Then
        SafeRedirectLocal("carrello.aspx?pricechanged=1")
        Return
    End If
    Dim currentDeliveryId As Integer
    If Not TryRebuildAndValidateCurrentDeliverySelection(True, currentDeliveryId) Then
        ShowCurrentShippingSelectionFailure()
        Return
    End If
    LeggiPagamenti()
    StoreCheckoutOrderSession(2, "Preventivo")
    Session("Ordine_DescrizioneBuonoSconto") = ""
    Session("Ordine_TotaleBuonoSconto") = 0
    Session("Ordine_TotaleBuonoScontoImponibile") = 0
    Session("Ordine_CodiceBuonoSconto") = ""
    Dim draft As CheckoutDraftState = Nothing
    Dim draftFailure As CheckoutFailureReason = CheckoutFailureReason.CartInvalid
    If Not TryCaptureAuthoritativeCheckoutDraft(2, draft, draftFailure) Then
        DispatchCheckoutFailure(draftFailure, "ValidateDraft")
        Return
    End If
    RedirectToOrdine()
End Sub


Protected Sub btInviaOrdine_Click(ByVal sender As Object, ByVal e As System.EventArgs) Handles btInviaOrdine.Click
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, CurrentCheckoutRequestId(), "01-final-click", "entered")
    If GetLoginIdSafe(0) <= 0 Then
        Session.Item("StavonelCarrello") = 1
        SafeRedirectLocal("/carrello.aspx?loginrequired=1#ksCartLoginRequired")
        Return
    End If
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, CurrentCheckoutRequestId(), "02-page-lifecycle", If(Page.IsPostBack, "postback", "invalid"))
    If Not ValidateCheckoutSubmitCsrfToken() Then
        CheckoutFailureRecoveryService.TracePhase(
            HttpContext.Current, CurrentCheckoutRequestId(), "03-csrf", "rejected")
        RejectCheckoutSubmitCsrf()
        Return
    End If
    If Not IsAddressEditorActionAllowed(sender) Then Return
    ClearCheckoutSubmitError()
    If Not IsCheckoutConfirmStep() Then
        SetCheckoutStep("checkout")
        SetAddressSelectionMessage("Rivedi il riepilogo finale prima di confermare l'ordine.")
        ApplyCheckoutStepUi()
        Return
    End If
    Dim validationReason As CheckoutFailureReason = CheckoutFailureReason.CartInvalid
    If TryGetCheckoutValidationFailure(validationReason) Then
        DispatchCheckoutFailure(validationReason, "04-checkout-validation")
        Return
    End If
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, CurrentCheckoutRequestId(), "04-checkout-validation", "passed")
    Dim checkoutCart As CartAuthoritativeReadModel = CartAuthoritativeReadModel.GetCurrent(HttpContext.Current)
    If checkoutCart Is Nothing OrElse Not checkoutCart.LoadSucceeded Then
        DispatchCheckoutFailure(CheckoutFailureReason.TechnicalTransient, "05-cart-read-model")
        Return
    End If
    If checkoutCart.GetAllItems().Rows.Count = 0 Then
        SetCheckoutStep("cart")
        If tOrdine IsNot Nothing Then tOrdine.Visible = False
        ShowCheckoutSubmitError("Il carrello è vuoto. Aggiungi almeno un articolo prima di inviare l'ordine.", False)
        Return
    End If
    If Not ValidateCheckoutBeforeConfirm() Then
        If CheckoutTerminalOutcomeDispatcher.HasDispatched(HttpContext.Current) Then Return
        DispatchCheckoutFailure(CheckoutFailureReason.ShippingAddressInvalid, "05-checkout-options")
        Return
    End If
    If Not TermsConsentAccepted() Then
        DispatchCheckoutFailure(CheckoutFailureReason.TermsNotAccepted, "04-checkout-terms")
        Return
    End If
    SetTermsConsentError("")
    CheckoutFailureRecoveryService.TracePhase(
        HttpContext.Current, CurrentCheckoutRequestId(), "05-checkout-options", "passed")
    Me.PnlDestinazione.Visible = False
    If Not ValidateOrderNotesLength() Then Return

    Dim shouldSendOrder As Boolean = False
    Try
        Aggiorna_Prezzi_Carrello()
        If _cartPriceRevalidationBlockedThisRequest Then
            SetCheckoutStep("confirm")
            SafeRedirectLocal("carrello.aspx?pricechanged=1")
            Return
        End If
        Dim currentDeliveryId As Integer
        If Not TryRebuildAndValidateCurrentDeliverySelection(True, currentDeliveryId) Then
            ShowCurrentShippingSelectionFailure()
            Return
        End If
        ApplyCurrentShippingAddress()

        If Not _cartPriceRevalidationBlockedThisRequest AndAlso (controlla_articoli_quantita_zero() = 1) Then

            LeggiPagamenti()

            Dim paramsSelect As New Dictionary(Of String, String)
            paramsSelect.Add("@IdUtenti", GetUtentiIdSafe(0).ToString())

            Dim dr As MySqlDataReader = ExecuteQueryGetDataReader(
                "UTENTI.AZIENDEID, AZIENDE.RAGIONESOCIALE",
                "UTENTI",
                "INNER JOIN AZIENDE ON UTENTI.AZIENDEID = AZIENDE.ID WHERE UTENTI.Id=@IdUtenti",
                paramsSelect)

            If dr IsNot Nothing Then
                Try
                    If dr.HasRows Then
                        dr.Read()
                        lblIntestDestinazione.Text = dr.Item("RAGIONESOCIALE").ToString()
                    End If
                Finally
                    dr.Close()
                End Try
            End If

            shouldSendOrder = True

        Else
            Qnt_Errata.Visible = True
        End If

    Catch ex As Exception
        LogCheckoutSubmitFailure(ex, "pre-dispatch")
        DispatchCheckoutFailure(CheckoutFailureReason.TechnicalTransient, "05-pre-dispatch", ex)
        Return
    End Try

    If shouldSendOrder AndAlso Not _cartPriceRevalidationBlockedThisRequest Then
        ' The final cart POST owns the first stock gate. An insufficient cart
        ' never enters ordine.aspx, cannot claim idempotency and cannot reach
        ' document creation or post-commit effects.
        If TryDispatchCurrentCheckoutStockFailure() Then Return
        Cookie = "N"
        SendOrder()
        Return
    End If

    If Not _cartPriceRevalidationBlockedThisRequest Then
        DispatchCheckoutFailure(CheckoutFailureReason.CartInvalid, "05-cart-quantity")
    End If
    End Sub

' =========================
' CITY REGISTRY - BLOCCO COMPLETO (Copia-Incolla)
' =========================

Protected Sub City_Bind_Data2(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not GuardCartSessionForSensitiveAction() Then Return
    riempi_ddl_citta(tbCap2.Text, ddlCitta2, tbProvincia2)
    Session("cityBinding") = 1
End Sub

Protected Sub riempi_ddl_citta(ByVal cap As String, ByVal cittaddl As DropDownList, ByVal provincia As TextBox, Optional ByVal citta As String = "")
    ' CHIAMATA SAFE (evita errore compile se il metodo non esiste nella reference)
    Dim ds As DataSet = GetCitiesFromPostcodeCodeSafe(cap)

    ConvertDataSetColumnToUpper(ds, "name_city")

    If ds IsNot Nothing AndAlso ds.Tables.Count > 0 Then
        cittaddl.DataSource = ds.Tables(0)
        cittaddl.DataTextField = ds.Tables(0).Columns("name_city").ToString().ToUpper()
        cittaddl.DataValueField = ds.Tables(0).Columns("name_city").ToString().ToUpper()
        cittaddl.DataBind()
    Else
        cittaddl.Items.Clear()
    End If

    If citta <> String.Empty Then
        Try
            If cittaddl.Items.Count > 0 Then
                cittaddl.Items(cittaddl.SelectedIndex).Selected = False
                Dim it As ListItem = cittaddl.Items.FindByValue(citta)
                If it IsNot Nothing Then it.Selected = True
            End If
        Catch
        End Try
    End If

    citta = String.Empty
    If cittaddl.Items.Count > 0 Then
        citta = cittaddl.Items(cittaddl.SelectedIndex).Text
    End If

    riempi_text_provincia(citta, provincia)
End Sub

Protected Sub ConvertDataSetColumnToUpper(ByRef ds As DataSet, ByVal columnName As String)
    If ds Is Nothing OrElse ds.Tables.Count = 0 Then Exit Sub
    If ds.Tables(0) Is Nothing Then Exit Sub
    If Not ds.Tables(0).Columns.Contains(columnName) Then Exit Sub

    For Each row As DataRow In ds.Tables(0).Rows
        If row IsNot Nothing AndAlso Not IsDBNull(row(columnName)) Then
            row(columnName) = row(columnName).ToString().ToUpperInvariant()
        End If
    Next
End Sub

Protected Sub riempi_text_provincia(ByVal citta As String, ByVal provincia As TextBox)
    If citta <> String.Empty Then
        ' CHIAMATA SAFE (evita errore compile se il metodo non esiste nella reference)
        Dim ds As DataSet = GetProvinceFromCitySafe(citta)

        Try
            If ds IsNot Nothing AndAlso ds.Tables.Count > 0 AndAlso ds.Tables(0).Rows.Count > 0 Then
                provincia.Text = ds.Tables(0).Rows(0)("abbreviation").ToString()
            Else
                provincia.Text = String.Empty
            End If
        Catch
            provincia.Text = String.Empty
        End Try
    Else
        provincia.Text = String.Empty
    End If
End Sub

Protected Sub Province_Bind_Data2(ByVal sender As Object, ByVal e As System.EventArgs)
    If Not GuardCartSessionForSensitiveAction() Then Return
    riempi_text_provincia(getDdlCittaValue(ddlCitta2), tbProvincia2)
    Session("cityBinding") = 1
End Sub

Protected Function getDdlCittaValue(ByVal ddlCitta As DropDownList) As String
    Dim value As String
    Try
        value = ddlCitta.Items(ddlCitta.SelectedIndex).Text
    Catch ex As Exception
        LogEx(ex, "SendOrder")
        value = ""
    End Try
    Return value
End Function

' =========================
' CITY REGISTRY - WRAPPER SAFE (USA cityRegistry ESISTENTE)
' Fix BC30112: evita conflitto con namespace CityRegistry
' =========================

Private Function GetCitiesFromPostcodeCodeSafe(ByVal cap As String) As DataSet
    Dim ds As New DataSet()
    Dim dt As New DataTable()
    dt.Columns.Add("name_city", GetType(String))
    ds.Tables.Add(dt)
    Try
        For Each item As CityRegistryAddressOption In LoadCityRegistryOptionsByCap(cap)
            dt.Rows.Add(item.Citta)
        Next
        Return ds
    Catch ex As Exception
        LogEx(ex, "GetCitiesFromPostcodeCodeSafe")
        Return ds
    End Try
End Function

Private Function GetProvinceFromCitySafe(ByVal citta As String) As DataSet
    Dim ds As New DataSet()
    Dim dt As New DataTable()
    dt.Columns.Add("abbreviation", GetType(String))
    ds.Tables.Add(dt)
    Try
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()
            Using cmd As New MySqlCommand("SELECT abbreviation_province FROM city_registry.cities WHERE name=@Citta ORDER BY abbreviation_province LIMIT 1", conn)
                cmd.Parameters.AddWithValue("@Citta", CleanCartAddressInput(citta))
                Dim value As Object = cmd.ExecuteScalar()
                If value IsNot Nothing AndAlso value IsNot DBNull.Value Then dt.Rows.Add(value.ToString())
            End Using
        End Using
        Return ds
    Catch ex As Exception
        LogEx(ex, "GetProvinceFromCitySafe")
        Return ds
    End Try
End Function

' =========================
' ExecuteQueryGetDataReader (normalizza nomi parametri)
' =========================
Protected Function ExecuteQueryGetDataReader(ByVal fields As String, ByVal table As String, Optional ByVal wherePart As String = "", Optional ByVal params As Dictionary(Of String, String) = Nothing) As MySqlDataReader

    Dim sqlString As String = "SELECT " & fields & " FROM " & table & NormalizeWherePart(wherePart)
    lastSqlString = sqlString

    Dim conn As New MySqlConnection

    Try
        Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
        If String.IsNullOrEmpty(connectionString) Then Return Nothing

        conn.ConnectionString = connectionString
        conn.Open()

        Dim cmd As New MySqlCommand With {
            .Connection = conn,
            .CommandType = CommandType.Text,
            .CommandText = sqlString
        }

        If params IsNot Nothing Then
            For Each paramName As String In params.Keys
                Dim p As String = paramName
                If Not p.StartsWith("@") AndAlso Not p.StartsWith("?") Then
                    p = "@" & p
                End If
                cmd.Parameters.AddWithValue(p, params(paramName))
            Next
        End If

        ' IMPORTANT: chiude automaticamente la connessione quando chiudi il reader
        Return cmd.ExecuteReader(CommandBehavior.CloseConnection)

    Catch ex As Exception
        LogEx(ex, "ExecuteQueryGetDataReader", sqlString)
        Try
            If conn IsNot Nothing AndAlso conn.State = ConnectionState.Open Then conn.Close()
        Catch
        End Try
        Return Nothing
    End Try

End Function

' =========================
' NormalizeWherePart
' =========================
Private Function NormalizeWherePart(ByVal wherePart As String) As String
    Dim wp As String = If(wherePart, "").Trim()
    If wp = "" Then Return ""

    Dim up As String = wp.ToUpperInvariant()

    If up.StartsWith("WHERE ") _
        OrElse up.StartsWith("INNER ") _
        OrElse up.StartsWith("LEFT ") _
        OrElse up.StartsWith("RIGHT ") _
        OrElse up.StartsWith("JOIN ") _
        OrElse up.StartsWith("ORDER ") _
        OrElse up.StartsWith("GROUP ") _
        OrElse up.StartsWith("LIMIT ") Then

        Return " " & wp
    End If

    If up.StartsWith("AND ") OrElse up.StartsWith("OR ") Then
        Return " WHERE 1=1 " & wp
    End If

    Return " WHERE " & wp
End Function

' =========================
' ExecuteDelete (UNA SOLA DEFINIZIONE)
' =========================
Protected Function ExecuteDelete(ByVal table As String, Optional ByVal wherePart As String = "", Optional ByVal params As Dictionary(Of String, String) = Nothing) As Object
    Dim sqlString As String = "DELETE FROM " & table & NormalizeWherePart(wherePart)
    ExecuteNonQuery(False, sqlString, params)
    Return Nothing
End Function

' =========================
' ExecuteUpdate (UNA SOLA DEFINIZIONE)
' =========================
Protected Function ExecuteUpdate(ByVal table As String, ByVal fieldAndValues As String, Optional ByVal wherePart As String = "", Optional ByVal params As Dictionary(Of String, String) = Nothing) As Object
    Dim sqlString As String = "UPDATE " & table & " set " & fieldAndValues & NormalizeWherePart(wherePart)
    ExecuteNonQuery(False, sqlString, params)
    Return Nothing
End Function

' =========================
' ExecuteNonQuery (Using: no Finally, no End Try sbilanciati)
' =========================
Protected Function ExecuteNonQuery(ByVal isStoredProcedure As Boolean, ByVal sqlString As String, Optional ByVal params As Dictionary(Of String, String) = Nothing) As Object

    lastSqlString = sqlString

    Dim connectionString As String = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
    If String.IsNullOrEmpty(connectionString) Then Return Nothing

    Try
        Using conn As New MySqlConnection(connectionString)
            conn.Open()

            Using cmd As New MySqlCommand()
                cmd.Connection = conn
                cmd.CommandText = sqlString

                If params IsNot Nothing Then
                    For Each paramName As String In params.Keys

                        Dim p As String = paramName
                        If Not p.StartsWith("@") AndAlso Not p.StartsWith("?") Then
                            p = "@" & p
                        End If

                        If p = "?parPrezzo" OrElse p = "?parPrezzoIvato" OrElse p = "@parPrezzo" OrElse p = "@parPrezzoIvato" Then
                            cmd.Parameters.Add(p, MySqlDbType.Decimal).Value = ParseDecimalForDb(params(paramName), 0D)
                        Else
                            cmd.Parameters.AddWithValue(p, params(paramName))
                        End If
                    Next
                End If

                If isStoredProcedure Then
                    cmd.CommandType = CommandType.StoredProcedure
                    cmd.Parameters.AddWithValue("?parRetVal", "0")
                    cmd.Parameters("?parRetVal").Direction = ParameterDirection.Output
                Else
                    cmd.CommandType = CommandType.Text
                End If

                cmd.ExecuteNonQuery()
            End Using
        End Using

    Catch ex As Exception
        LogEx(ex, "ExecuteNonQuery", sqlString)
    End Try

    Return Nothing
End Function

' =========================
' SAFE PARSING HELPERS
' =========================

Private Function SafeIntFromText(ByVal value As Object, Optional ByVal def As Integer = 0) As Integer
    Try
        If value Is Nothing OrElse value Is DBNull.Value Then Return def

        Dim s As String = value.ToString().Trim()
        If s = "" Then Return def

        s = s.Replace(ChrW(8364), "").Replace("%", "").Trim()
        s = s.Replace("âˆ’", "-")

        ' rimuovo separatori comuni
        s = s.Replace(".", "").Replace(",", "").Replace(" ", "")

        Dim n As Integer
        If Integer.TryParse(s, n) Then Return n

        Return def
    Catch
        Return def
    End Try
End Function

Private Function SafeDblFromText(ByVal value As Object, Optional ByVal def As Double = 0) As Double
    Try
        Return Convert.ToDouble(ParseDecimalForDb(value, CDec(def)), CultureInfo.InvariantCulture)
    Catch
        Return def
    End Try
End Function
Private Function SafeInt(ByVal value As Object, Optional ByVal def As Integer = 0) As Integer
    Return SafeIntFromText(value, def)
End Function

Private Function SafeDbl(ByVal value As Object, Optional ByVal def As Double = 0) As Double
    Return SafeDblFromText(value, def)
End Function

' SafeMoney: per importi in euro (Label spesso tipo "€ 1.234,56")
Private Function SafeMoney(ByVal value As Object, Optional ByVal def As Double = 0) As Double
    Try
        Return Convert.ToDouble(ParseDecimalForDb(value, CDec(def)), CultureInfo.InvariantCulture)
    Catch
        Return def
    End Try
End Function

Private Function GetInventoryErrorKeys() As HashSet(Of String)
    Dim result As New HashSet(Of String)(StringComparer.Ordinal)
    Dim raw As String = ""
    If Session(OrderInventoryAvailabilityService.SessionLineKeysKey) IsNot Nothing Then
        raw = Convert.ToString(Session(OrderInventoryAvailabilityService.SessionLineKeysKey))
    End If
    If String.IsNullOrWhiteSpace(raw) Then Return result

    For Each part As String In raw.Split("|"c)
        Dim key As String = If(part, "").Trim()
        If key <> "" Then result.Add(key)
    Next
    Return result
End Function

Protected Sub CartInventoryItemDataBound(ByVal sender As Object, ByVal e As RepeaterItemEventArgs)
    If e Is Nothing OrElse e.Item Is Nothing Then Return
    If e.Item.ItemType <> ListItemType.Item AndAlso e.Item.ItemType <> ListItemType.AlternatingItem Then Return

    Dim errorKeys As HashSet(Of String) = GetInventoryErrorKeys()
    If errorKeys.Count = 0 Then Return

    Dim articleId As Integer = SafeInt(DataBinder.Eval(e.Item.DataItem, "ArticoliId"), 0)
    Dim tcId As Integer = SafeInt(DataBinder.Eval(e.Item.DataItem, "TCId"), -1)
    Dim key As String = articleId.ToString(CultureInfo.InvariantCulture) & ":" & tcId.ToString(CultureInfo.InvariantCulture)
    If Not errorKeys.Contains(key) Then Return

    Dim row As HtmlTableRow = TryCast(e.Item.FindControl("CartItemRow"), HtmlTableRow)
    If row Is Nothing Then Return
    row.Attributes("class") = "tf-cart-item ks-cart-inventory-error"
    row.Attributes("style") = "background-color:#fff7f7;box-shadow:inset 4px 0 0 #e12825;"
    row.Attributes("aria-describedby") = "pnlOrderInventoryAvailability"
End Sub

    ' Gestisce OnItemDataBound="rPromo_ItemDataBound" dei repeater rPromo nei template
    Protected Sub rPromo_ItemDataBound(ByVal sender As Object, ByVal e As RepeaterItemEventArgs)

    If e Is Nothing OrElse e.Item Is Nothing Then Exit Sub

    If e.Item.ItemType <> ListItemType.Item AndAlso e.Item.ItemType <> ListItemType.AlternatingItem Then
        Exit Sub
    End If

    Dim lblOfferta As Label = TryCast(e.Item.FindControl("lblOfferta"), Label)
    If lblOfferta Is Nothing Then Exit Sub
    lblOfferta.Visible = False
    Dim priceContext As StorefrontPriceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(HttpContext.Current)
    If priceContext Is Nothing OrElse priceContext.PriceListId <= 0 OrElse
       priceContext.CompanyId <> GetSessionInt("AziendaID", 0) Then Exit Sub

    Dim articleId As Integer = SafeInt(DataBinder.Eval(e.Item.DataItem, "ID"), 0)
    Dim tcId As Integer = SafeInt(DataBinder.Eval(e.Item.DataItem, "TCid"), -1)
    Dim detailId As Integer = SafeInt(DataBinder.Eval(e.Item.DataItem, "OfferteDettagliId"), 0)
    Dim baseNet As Decimal
    Dim baseGross As Decimal
    If Not TryReadDatabaseDecimal(DataBinder.Eval(e.Item.DataItem, "Prezzo"), baseNet) OrElse
       Not TryReadDatabaseDecimal(DataBinder.Eval(e.Item.DataItem, "PrezzoIvato"), baseGross) OrElse
       baseNet <= 0D OrElse baseGross <= 0D Then Exit Sub
    Dim eligibilityContext As ProductPromotionEligibilityContext =
        ProductPromotionEligibilityResolver.CreateContext(HttpContext.Current, priceContext.CompanyId, priceContext.PriceListId, 0)
    If eligibilityContext Is Nothing OrElse eligibilityContext.IsAuthenticated <> priceContext.IsAuthenticated Then Exit Sub
    Dim model As ProductPromotionDisplayModel = ProductPromotionDisplayHelper.BuildForProduct(
        ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString,
        articleId,
        tcId,
        eligibilityContext,
        baseNet,
        baseGross)
    If model Is Nothing OrElse model.Offers Is Nothing Then Exit Sub

    Dim authorizedOffer As ProductPromotionOffer = model.Offers.Find(
        Function(offer As ProductPromotionOffer) offer IsNot Nothing AndAlso offer.OfferDetailId = detailId)
    If authorizedOffer Is Nothing Then Exit Sub

    Dim useNetPrice As Boolean = (GetSessionInt("IvaTipo", 0) = 1)
    Dim promoPrice As Decimal = If(useNetPrice, authorizedOffer.PriceNet, authorizedOffer.PriceGross)
    Dim basePrice As Decimal = If(useNetPrice, baseNet, baseGross)
    If promoPrice <= 0D OrElse basePrice <= 0D OrElse promoPrice >= basePrice Then Exit Sub

    Dim discountPercent As Decimal = Math.Round(
        (1D - (promoPrice / basePrice)) * 100D,
        0,
        MidpointRounding.AwayFromZero)
    If discountPercent < 1D OrElse discountPercent > 99D Then Exit Sub

    lblOfferta.Text = ProductPromotionDisplayHelper.BuildCartOfferText(
        authorizedOffer.QntMinima,
        authorizedOffer.Multipli,
        discountPercent,
        authorizedOffer.EndsOn)
    lblOfferta.Visible = Not String.IsNullOrWhiteSpace(lblOfferta.Text)

    End Sub

Private Function TryReadDatabaseDecimal(ByVal value As Object, ByRef result As Decimal) As Boolean
    result = 0D
    If value Is Nothing OrElse value Is DBNull.Value Then Return False

    Try
        Select Case Type.GetTypeCode(value.GetType())
            Case TypeCode.Byte, TypeCode.SByte,
                 TypeCode.Int16, TypeCode.UInt16,
                 TypeCode.Int32, TypeCode.UInt32,
                 TypeCode.Int64, TypeCode.UInt64,
                 TypeCode.Single, TypeCode.Double, TypeCode.Decimal
                result = Convert.ToDecimal(value, CultureInfo.InvariantCulture)
                Return True
        End Select
    Catch
    End Try

    Return False
End Function

    ' =========================
' RADIOBUTTON COMPAT (ASP.NET + ConwayControls)
' =========================
Private Function GetControlBool(ByVal c As Control, ByVal propName As String, Optional ByVal def As Boolean = False) As Boolean
    If c Is Nothing Then Return def
    Try
        Dim pi = c.GetType().GetProperty(propName)
        If pi Is Nothing Then Return def
        Dim v As Object = pi.GetValue(c, Nothing)
        If v Is Nothing OrElse v Is DBNull.Value Then Return def
        Return Convert.ToBoolean(v)
    Catch
        Return def
    End Try
End Function

Private Sub SetControlBool(ByVal c As Control, ByVal propName As String, ByVal value As Boolean)
    If c Is Nothing Then Exit Sub
    Try
        Dim pi = c.GetType().GetProperty(propName)
        If pi Is Nothing OrElse Not pi.CanWrite Then Exit Sub
        pi.SetValue(c, value, Nothing)
    Catch
        ' NOP
    End Try
End Sub

Private Function RbEnabled(ByVal rb As Control) As Boolean
    Return GetControlBool(rb, "Enabled", False)
End Function



    ' ============================================================
    ' SEO helpers locali (compatibilitÃ : SeoBuilder non disponibile)
    ' ============================================================

    Private Shared Sub AddOrReplaceMeta(ByVal page As System.Web.UI.Page, ByVal metaName As String, ByVal metaContent As String)
        If page Is Nothing OrElse page.Header Is Nothing Then Exit Sub

        Dim found As System.Web.UI.HtmlControls.HtmlMeta = Nothing
        For Each ctrl As Control In page.Header.Controls
            Dim m As System.Web.UI.HtmlControls.HtmlMeta = TryCast(ctrl, System.Web.UI.HtmlControls.HtmlMeta)
            If m IsNot Nothing AndAlso String.Equals(m.Name, metaName, StringComparison.OrdinalIgnoreCase) Then
                found = m
                Exit For
            End If
        Next

        If found Is Nothing Then
            If String.Equals(metaName, "description", StringComparison.OrdinalIgnoreCase) Then
                page.MetaDescription = metaContent
            ElseIf String.Equals(metaName, "keywords", StringComparison.OrdinalIgnoreCase) Then
                page.MetaKeywords = metaContent
            End If
            Exit Sub
        End If

        found.Content = metaContent
    End Sub

    Private Shared Sub SetCanonical(ByVal page As System.Web.UI.Page, ByVal canonicalUrl As String)
        If page Is Nothing OrElse page.Header Is Nothing Then Exit Sub
        If String.IsNullOrWhiteSpace(canonicalUrl) Then Exit Sub

        Dim found As System.Web.UI.HtmlControls.HtmlLink = Nothing
        For Each ctrl As Control In page.Header.Controls
            Dim l As System.Web.UI.HtmlControls.HtmlLink = TryCast(ctrl, System.Web.UI.HtmlControls.HtmlLink)
            If l IsNot Nothing Then
                Dim rel As String = Convert.ToString(l.Attributes("rel"))
                If String.Equals(rel, "canonical", StringComparison.OrdinalIgnoreCase) Then
                    found = l
                    Exit For
                End If
            End If
        Next

        If found Is Nothing Then Exit Sub

        found.Href = canonicalUrl
    End Sub
    Private Shared Function BuildSimplePageJsonLd(ByVal pageTitle As String, ByVal descr As String, ByVal canonicalUrl As String) As String
        Dim sb As New StringBuilder()
        sb.Append("{""@context"":""https://schema.org"",""@type"":""WebPage""")
        sb.Append(",""name"":""").Append(JsonEscape(pageTitle)).Append("""")
        sb.Append(",""url"":""").Append(JsonEscape(canonicalUrl)).Append("""")
        If Not String.IsNullOrEmpty(descr) Then
            sb.Append(",""description"":""").Append(JsonEscape(descr)).Append("""")
        End If
        sb.Append("}")
        Return sb.ToString()
    End Function
    Private Shared Sub SetJsonLdOnMaster(ByVal page As System.Web.UI.Page, ByVal jsonLd As String)
        Try
            Dim m As Object = page.Master
            If m IsNot Nothing Then
                Dim prop = m.GetType().GetProperty("SeoJsonLd")
                If prop IsNot Nothing AndAlso prop.CanWrite Then
                    prop.SetValue(m, jsonLd, Nothing)
                    Return
                End If
            End If
        Catch
            ' NOP
        End Try

        Try
            Dim ph As Control = page.Header.FindControl("HeadContent")
            If ph Is Nothing Then
                ' fallback: inject directly in <head>
                ph = page.Header
            End If

            Dim lit As New Literal()
            lit.ID = "litJsonLd"
            lit.Text = "<script type=""application/ld+json"">" & jsonLd & "</script>"
            ph.Controls.Add(lit)
        Catch
            ' NOP
        End Try
    End Sub

    Private Shared Function JsonEscape(ByVal s As String) As String
        If s Is Nothing Then Return ""
        Dim sb As New StringBuilder(s.Length + 16)

        For Each ch As Char In s
            Select Case ch
                Case """"c
                    ' JSON: \"
                    sb.Append("\\")
                    sb.Append(ChrW(34))
                Case "\"c
                    ' JSON: \\
                    sb.Append("\\\\")
                Case ControlChars.Cr
                    sb.Append("\\r")
                Case ControlChars.Lf
                    sb.Append("\\n")
                Case ControlChars.Tab
                    sb.Append("\\t")
                Case Else
                    Dim code As Integer = AscW(ch)
                    If code < 32 Then
                        sb.Append("\\u").Append(code.ToString("x4"))
                    Else
                        sb.Append(ch)
                    End If
            End Select
        Next

        Return sb.ToString()
    End Function
End Class

