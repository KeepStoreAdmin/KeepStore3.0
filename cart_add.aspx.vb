Imports System
Imports System.Collections
Imports System.Collections.Specialized
Imports System.Globalization
Imports System.Text.RegularExpressions
Imports System.Web
Imports System.Collections.Generic

Partial Class cart_add
    Inherits AntiCsrfPage

    Private Const PdpQuantityUpdateFeedbackKey As String = "ks_pdp_cart_quantity_update"
    ' PDP-ADD-OPENS-MINICART-1A: segnale dedicato per aprire il carrello laterale sulla scheda dopo un'aggiunta riuscita
    ' (main = pulsante principale o barra del telefono, bundle = "Acquista tutti"); non si deduce da ks_cart_feedback_kind.
    Private Const CartFeedbackOpenKey As String = "ks_cart_feedback_open"
    Private Const IndeterminateMessage As String = "Non è stato possibile confermare l'aggiornamento. Aggiorna il carrello e riprova."
    Private Const CartRecoveryCodeKey As String = "ks_cart_recovery_code"
    Private Const CartRecoveryCreatedUtcKey As String = "ks_cart_recovery_created_utc"
    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        If Not String.Equals(Request.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase) Then
            Response.StatusCode = 405
            Response.TrySkipIisCustomErrors = True
            Response.Headers("Allow") = "POST"
            Response.ContentType = "text/plain"
            Response.Write("Metodo non consentito.")
            Context.ApplicationInstance.CompleteRequest()
            Return
        End If

        If Not IsSameOriginRequest() OrElse
           Not CatalogAsyncCartSupport.ValidateCsrfToken(HttpContext.Current, Request.Form("csrfToken")) Then
            Reject(403, "Richiesta non autorizzata.")
            Return
        End If

        Dim cartReturnUrl As String = StorefrontReturnUrlPolicy.FirstValidCartMutationReturnUrl(
            HttpContext.Current,
            Convert.ToString(Request.Form("ReturnUrl")),
            If(Request.UrlReferrer IsNot Nothing, Request.UrlReferrer.AbsoluteUri, String.Empty),
            Convert.ToString(Session("Carrello_Pagina")))
        If cartReturnUrl = String.Empty Then cartReturnUrl = "/articoli.aspx"
        Session("Carrello_Pagina") = cartReturnUrl

        Dim actionValues As NameValueCollection = Nothing
        Dim packedAction As String = Convert.ToString(Request.Form("ksCartAction"))
        If Not String.IsNullOrWhiteSpace(packedAction) Then actionValues = HttpUtility.ParseQueryString(packedAction)

        ' SITE-HIDDEN-PRICES-1A: con i prezzi visibili solo dopo l'accesso il visitatore non ha carrello: va ad accedere e torna all'articolo.
        If KeepStorePriceVisibility.HiddenForVisitor(HttpContext.Current) Then
            Dim wantedArticleId As Integer = 0
            Dim wantedTcId As Integer = -1
            Integer.TryParse(ReadActionValue(actionValues, "id"), wantedArticleId)
            Integer.TryParse(ReadActionValue(actionValues, "TCid"), wantedTcId)
            RedirectAfterPost(If(wantedArticleId > 0,
                                 KeepStorePriceVisibility.LoginUrlForArticle(HttpContext.Current, wantedArticleId, wantedTcId),
                                 PostLoginReturnUrlPolicy.BuildLoginUrl(HttpContext.Current, cartReturnUrl)))
            Return
        End If

        Dim operation As String = If(ReadActionValue(actionValues, "operation"), "missing").Trim().ToLowerInvariant()
        If operation = String.Empty Then operation = "cart-add"

        Dim requestId As String = String.Empty
        If Not CartMutationIdempotencyService.NormalizeRequestId(ReadActionValue(actionValues, "requestId"), requestId) Then
            If IsRemovalOperation(operation) Then
                RedirectRemovalOutcome(cartReturnUrl, "mutation_failed")
            Else
                RedirectMutationFailure(cartReturnUrl)
            End If
            Return
        End If

        Select Case operation
            Case "cart-add"
                HandleStandardAction(actionValues, requestId, cartReturnUrl, False)
            Case "cart-set"
                HandleStandardAction(actionValues, requestId, cartReturnUrl, True)
            Case "pdp-bundle"
                HandleBundleAction(actionValues, requestId, cartReturnUrl)
            Case "cart-remove-row"
                HandleRemovalAction(actionValues, requestId, cartReturnUrl, False)
            Case "cart-clear"
                HandleRemovalAction(actionValues, requestId, cartReturnUrl, True)
            Case Else
                RedirectMutationFailure(cartReturnUrl)
        End Select
    End Sub

    Private Sub HandleRemovalAction(ByVal actionValues As NameValueCollection,
                                    ByVal requestId As String,
                                    ByVal cartReturnUrl As String,
                                    ByVal clearAll As Boolean)
        Dim cartRowId As Integer = 0
        If Not clearAll AndAlso
           (Not Integer.TryParse(ReadActionValue(actionValues, "rowId"), cartRowId) OrElse cartRowId <= 0) Then
            RedirectRemovalOutcome(cartReturnUrl, "mutation_failed")
            Return
        End If

        Dim operationType As String = If(clearAll, "cart-clear", "cart-remove-row")
        Dim payload As String = If(clearAll,
                                   CartMutationIdempotencyService.BuildClearCartPayload(),
                                   CartMutationIdempotencyService.BuildRemoveRowPayload(cartRowId))
        If Not TryAcquireIntent(requestId, operationType, payload, cartReturnUrl) Then Return

        Dim result As CartOwnerRemovalResult = If(clearAll,
            CartMutationService.ClearCartForCurrentOwner(HttpContext.Current),
            CartMutationService.RemoveCartRowForCurrentOwner(HttpContext.Current, cartRowId))
        If result Is Nothing OrElse Not result.Succeeded OrElse (Not clearAll AndAlso result.AffectedRows <> 1) Then
            If result IsNot Nothing AndAlso result.IsIndeterminate Then
                RedirectRemovalOutcome(cartReturnUrl, "mutation_indeterminate")
            Else
                CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
                RedirectRemovalOutcome(cartReturnUrl, "mutation_failed")
            End If
            Return
        End If

        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
        CartMutationIdempotencyService.ClearProgressiveRequestIds(
            HttpContext.Current, If(clearAll, "cart-clear:", "cart-remove:"))
        RedirectRemovalOutcome(cartReturnUrl, If(result.WasNoOp, "clear_already_empty",
                                                 If(clearAll, "clear_ok", "remove_ok")))
    End Sub

    Private Sub HandleStandardAction(ByVal actionValues As NameValueCollection,
                                     ByVal requestId As String,
                                     ByVal cartReturnUrl As String,
                                     ByVal setAbsoluteQuantity As Boolean)
        Dim articleId As Integer = 0
        If Not Integer.TryParse(ReadActionValue(actionValues, "id"), articleId) OrElse articleId <= 0 Then
            RedirectMutationFailure(cartReturnUrl)
            Return
        End If

        Dim tcId As Integer = -1
        Integer.TryParse(ReadActionValue(actionValues, "tcid"), tcId)
        If tcId <= 0 Then tcId = -1

        Dim quantityRaw As String
        If setAbsoluteQuantity Then
            Dim quantityFieldName As String = ReadActionValue(actionValues, "qtyField")
            If Not IsSafeQuantityFieldName(quantityFieldName) Then
                RedirectPdpFailure(articleId, tcId)
                Return
            End If
            quantityRaw = Convert.ToString(Request.Form(quantityFieldName))
        Else
            quantityRaw = ReadActionValue(actionValues, "qty")
        End If

        ' CART-QUANTITY-COMMA-1A: la quantita scritta dal cliente e solo un intero da 1 a 9999. Un testo diverso ("1,5") non cambia il
        ' carrello e il messaggio dice perche; dal carrello laterale (campo ksMiniQty_) si va al carrello, dove la riga si corregge.
        Dim requestedQuantity As Integer = 0
        If setAbsoluteQuantity Then
            If Not CartQuantityRule.TryParseLineText(quantityRaw, requestedQuantity) Then
                If ReadActionValue(actionValues, "qtyField").StartsWith("ksMiniQty_", StringComparison.Ordinal) Then
                    RedirectMutationFailure(ResolveUrl("~/carrello.aspx"), CartQuantityRule.InvalidLineQuantityMessage)
                Else
                    RedirectPdpFailure(articleId, tcId, "invalid-quantity")
                End If
                Return
            End If
        ElseIf Not CartQuantityRule.TryParseDeltaText(quantityRaw, requestedQuantity) Then
            RedirectPdpFailure(articleId, tcId)
            Return
        End If
        Dim quantity As Decimal = CDec(requestedQuantity)

        Dim operationType As String = If(setAbsoluteQuantity, "cart-set", "cart-add")
        Dim payload As String = If(setAbsoluteQuantity,
                                   CartMutationIdempotencyService.BuildSetQuantityPayload(articleId, tcId, quantity),
                                   CartMutationIdempotencyService.BuildStandardPayload(articleId, tcId, quantity))
        If Not TryAcquireIntent(requestId, operationType, payload, cartReturnUrl, articleId, tcId) Then Return
        ' Un messaggio rimasto da una richiesta precedente non deve comparire accanto all'esito di questa.
        ClearCartFeedbackSession()

        If Not setAbsoluteQuantity AndAlso quantity = 0D Then
            CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
            RedirectAfterPost(cartReturnUrl)
            Return
        End If

        Dim result As CartStandardMutationResult
        Try
            If setAbsoluteQuantity Then
                result = CartMutationService.SetStandardProductQuantityForCurrentOwner(
                    HttpContext.Current, articleId, tcId, quantity)
            Else
                result = CartMutationService.AddStandardProductForCurrentOwner(
                    HttpContext.Current, articleId, tcId, quantity)
            End If
        Catch ex As Exception
            CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
            Try
                KeepStoreLog.Error("cart_add.aspx", "Errore aggiornamento singolo carrello.", ex, HttpContext.Current)
            Catch
                System.Diagnostics.Trace.TraceError("Native single cart mutation logging failed.")
            End Try
            RedirectMutationFailure(ResolveUrl("~/carrello.aspx"), IndeterminateMessage)
            Return
        End Try

        If result Is Nothing OrElse Not result.Succeeded OrElse
           result.FailureKind <> CartMutationFailureKind.None OrElse result.ArticleId <> articleId Then
            If result IsNot Nothing AndAlso Not result.Succeeded AndAlso
               (result.FailureKind = CartMutationFailureKind.Commercial OrElse
                result.FailureKind = CartMutationFailureKind.StockInsufficient) Then
                CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
                RedirectPdpFailure(articleId, tcId)
            Else
                CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
                RedirectMutationFailure(ResolveUrl("~/carrello.aspx"), IndeterminateMessage)
            End If
            Return
        End If

        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
        If setAbsoluteQuantity Then CartMutationIdempotencyService.ClearProgressiveRequestIds(HttpContext.Current, "cart-set:mini:")
        StoreStandardFeedback(result, cartReturnUrl, setAbsoluteQuantity)
        RedirectAfterPost(WithoutCartFailureFlag(cartReturnUrl))
    End Sub

    Private Sub HandleBundleAction(ByVal actionValues As NameValueCollection,
                                   ByVal requestId As String,
                                   ByVal cartReturnUrl As String)
        Dim bundleItems As List(Of CartStandardBatchMutationRequest) = Nothing
        If Not TryParseBundleItems(ReadActionValue(actionValues, "items"), bundleItems) Then
            RedirectMutationFailure(cartReturnUrl)
            Return
        End If

        Dim normalizedItems As List(Of CartStandardBatchMutationRequest) = Nothing
        Dim payload As String = String.Empty
        If Not CartMutationIdempotencyService.TryNormalizeStandardBatchItems(
            bundleItems, 20, normalizedItems, payload) Then
            RedirectMutationFailure(cartReturnUrl)
            Return
        End If
        If Not TryAcquireIntent(requestId, "pdp-bundle", payload, cartReturnUrl) Then Return

        Dim batchResult As CartStandardBatchMutationResult = Nothing
        Try
            batchResult = CartMutationService.AddStandardProductsBatchForCurrentOwner(
                HttpContext.Current, bundleItems)
        Catch ex As Exception
            CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
            Try
                KeepStoreLog.Error("cart_add.aspx", "Errore aggiunta bundle PDP.", ex, HttpContext.Current)
            Catch logError As Exception
                System.Diagnostics.Trace.TraceError("cart_add bundle logging failed. Error type: " & logError.GetType().Name & ".")
            End Try
            RedirectMutationFailure(ResolveUrl("~/carrello.aspx"), IndeterminateMessage)
            Return
        End Try

        If batchResult Is Nothing OrElse Not batchResult.Succeeded OrElse
           batchResult.FailureKind <> CartMutationFailureKind.None OrElse
           batchResult.Items Is Nothing OrElse batchResult.Items.Count = 0 OrElse
           batchResult.Items.Exists(Function(item) item Is Nothing OrElse Not item.Succeeded OrElse
                                                  item.FailureKind <> CartMutationFailureKind.None) Then
            ' Commercial failures are returned only after a confirmed rollback.
            If batchResult IsNot Nothing AndAlso Not batchResult.Succeeded AndAlso
               batchResult.Items IsNot Nothing AndAlso batchResult.Items.Count = 0 AndAlso
               (batchResult.FailureKind = CartMutationFailureKind.Commercial OrElse
                batchResult.FailureKind = CartMutationFailureKind.StockInsufficient) Then
                CartMutationIdempotencyService.AbandonIntent(HttpContext.Current, requestId)
                If batchResult.FailureKind = CartMutationFailureKind.StockInsufficient Then
                    RedirectMutationFailure(cartReturnUrl, "Disponibilità insufficiente per la quantità richiesta. I prodotti selezionati non sono stati aggiunti.")
                Else
                    RedirectMutationFailure(cartReturnUrl, "I prodotti selezionati non sono stati aggiunti. Verifica disponibilità e prezzo.")
                End If
            Else
                CartMutationIdempotencyService.MarkCurrentIntentIndeterminate(HttpContext.Current, True)
                RedirectMutationFailure(ResolveUrl("~/carrello.aspx"), IndeterminateMessage)
            End If
            Return
        End If

        CartMutationIdempotencyService.CompleteIntent(HttpContext.Current, requestId)
        Session("ks_cart_feedback_kind") = "multi"
        Session("ks_cart_feedback_product_name") = ""
        Session("ks_cart_feedback_article_id") = 0
        Session("ks_cart_feedback_tcid") = -1
        Session("ks_cart_feedback_count") = batchResult.Items.Count
        Session("ks_cart_feedback_created_utc") = DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)
        If IsPdpReturnUrl(cartReturnUrl) Then
            Session(CartFeedbackOpenKey) = "bundle"
        Else
            Session.Remove(CartFeedbackOpenKey)
        End If
        RedirectAfterPost(WithoutCartFailureFlag(cartReturnUrl))
    End Sub

    Private Function TryAcquireIntent(ByVal requestId As String,
                                      ByVal operationType As String,
                                      ByVal payload As String,
                                      ByVal cartReturnUrl As String,
                                      Optional ByVal articleId As Integer = 0,
                                      Optional ByVal tcId As Integer = -1) As Boolean
        Dim decision As CartMutationIntentDecision = CartMutationIdempotencyService.RegisterIntent(
            HttpContext.Current, requestId, operationType, payload)
        If decision = CartMutationIntentDecision.Completed Then
            If IsRemovalOperation(operationType) Then
                RedirectRemovalOutcome(cartReturnUrl, "cart_already_updated")
            Else
                RedirectAfterPost(cartReturnUrl)
            End If
            Return False
        End If
        If decision = CartMutationIntentDecision.Indeterminate Then
            RedirectIntentOrRemovalFailure(cartReturnUrl, operationType, articleId, tcId,
                                           "mutation_indeterminate", IndeterminateMessage)
            Return False
        End If
        If decision = CartMutationIntentDecision.Collision Then
            Try
                KeepStoreLog.Info("cart_add.aspx", "Richiesta carrello rifiutata per collisione idempotente.", HttpContext.Current)
            Catch
            End Try
            RedirectIntentOrRemovalFailure(cartReturnUrl, operationType, articleId, tcId, "mutation_failed")
            Return False
        End If
        If decision = CartMutationIntentDecision.Invalid Then
            RedirectIntentOrRemovalFailure(cartReturnUrl, operationType, articleId, tcId, "mutation_failed")
            Return False
        End If
        If decision = CartMutationIntentDecision.Processing OrElse decision = CartMutationIntentDecision.CapacityExceeded Then
            Response.Headers("Retry-After") = "1"
            RedirectIntentOrRemovalFailure(cartReturnUrl, operationType, articleId, tcId,
                                           "mutation_processing", "Aggiornamento carrello in corso. Riprova tra poco.")
            Return False
        End If

        Dim beginDecision As CartMutationIntentDecision = CartMutationIdempotencyService.BeginIntent(
            HttpContext.Current, requestId, operationType, payload)
        If beginDecision = CartMutationIntentDecision.Completed Then
            If IsRemovalOperation(operationType) Then
                RedirectRemovalOutcome(cartReturnUrl, "cart_already_updated")
            Else
                RedirectAfterPost(cartReturnUrl)
            End If
            Return False
        End If
        If beginDecision = CartMutationIntentDecision.Indeterminate Then
            RedirectIntentOrRemovalFailure(cartReturnUrl, operationType, articleId, tcId,
                                           "mutation_indeterminate", IndeterminateMessage)
            Return False
        End If
        If beginDecision <> CartMutationIntentDecision.Accepted Then
            If beginDecision = CartMutationIntentDecision.Processing OrElse
               beginDecision = CartMutationIntentDecision.CapacityExceeded Then Response.Headers("Retry-After") = "1"
            RedirectIntentOrRemovalFailure(cartReturnUrl, operationType, articleId, tcId,
                                           If(beginDecision = CartMutationIntentDecision.Processing OrElse
                                              beginDecision = CartMutationIntentDecision.CapacityExceeded,
                                              "mutation_processing", "mutation_failed"))
            Return False
        End If
        Return True
    End Function

    Private Function TryParseBundleItems(
        ByVal rawItems As String,
        ByRef items As List(Of CartStandardBatchMutationRequest)) As Boolean

        items = New List(Of CartStandardBatchMutationRequest)()
        Dim values As String() = If(rawItems, String.Empty).Split(";"c)
        If values.Length = 0 OrElse values.Length > 20 Then Return False

        For Each rawItem As String In values
            Dim parts As String() = rawItem.Split(","c)
            If parts.Length <> 3 Then Return False

            Dim articleId As Integer = 0
            Dim tcId As Integer = -1
            Dim quantity As Integer = 0
            If Not Integer.TryParse(parts(0), NumberStyles.Integer, CultureInfo.InvariantCulture, articleId) OrElse articleId <= 0 Then Return False
            Integer.TryParse(parts(1), NumberStyles.Integer, CultureInfo.InvariantCulture, tcId)
            If tcId <= 0 Then tcId = -1
            If Not CartQuantityRule.TryParseLineText(parts(2), quantity) Then Return False

            items.Add(New CartStandardBatchMutationRequest With {
                .ArticleId = articleId,
                .RequestedTCId = tcId,
                .QuantityDelta = CDec(quantity)
            })
        Next

        Return items.Count > 0
    End Function

    Private Function IsSafeQuantityFieldName(ByVal fieldName As String) As Boolean
        Return Not String.IsNullOrWhiteSpace(fieldName) AndAlso fieldName.Length <= 128 AndAlso
               Regex.IsMatch(fieldName, "^[A-Za-z0-9_$:-]+$", RegexOptions.CultureInvariant)
    End Function

    ' SIDECART-FEEDBACK-1A: il messaggio dice che cosa e successo alla quantita della variante (quella precedente e letta
    ' dal servizio nella stessa transazione): aumento = "aggiunto", diminuzione = "Quantita aggiornata" (sulla scheda dello
    ' stesso articolo la riga sotto la quantita, come aggiungi.aspx), uguale = "Gia nel carrello". Il cassetto invia con
    ' fetch (Sec-Fetch-Mode diverso da navigate) e mostra gia l'esito: nessun messaggio lasciato per la pagina successiva;
    ' senza l'intestazione (browser vecchi) il messaggio resta come prima.
    Private Sub StoreStandardFeedback(ByVal result As CartStandardMutationResult,
                                      ByVal cartReturnUrl As String,
                                      ByVal setAbsoluteQuantity As Boolean)
        If Not IsNavigationRequest() Then Return
        If result.Quantity > result.PreviousQuantity Then
            StoreSingleFeedback(result, "single")
            ' Solo "Acquista" della scheda (quantita assoluta) che torna alla scheda dello stesso articolo.
            If setAbsoluteQuantity AndAlso IsPdpReturnFor(cartReturnUrl, result.ArticleId) Then Session(CartFeedbackOpenKey) = "main"
        ElseIf result.Quantity < result.PreviousQuantity Then
            If IsPdpReturnFor(cartReturnUrl, result.ArticleId) Then
                Session(PdpQuantityUpdateFeedbackKey) = result.ArticleId.ToString(CultureInfo.InvariantCulture) & "|" &
                    If(result.TCId > 0, result.TCId, -1).ToString(CultureInfo.InvariantCulture) & "|" &
                    result.Quantity.ToString(CultureInfo.InvariantCulture)
            Else
                StoreSingleFeedback(result, "updated")
            End If
        Else
            StoreSingleFeedback(result, "unchanged")
        End If
    End Sub

    Private Function IsNavigationRequest() As Boolean
        Dim mode As String = If(Request.Headers("Sec-Fetch-Mode"), String.Empty).Trim()
        Return mode = String.Empty OrElse String.Equals(mode, "navigate", StringComparison.OrdinalIgnoreCase)
    End Function

    Private Shared Function IsPdpReturnUrl(ByVal returnUrl As String) As Boolean
        If String.IsNullOrWhiteSpace(returnUrl) Then Return False
        Dim queryIndex As Integer = returnUrl.IndexOf("?"c)
        Dim path As String = If(queryIndex < 0, returnUrl, returnUrl.Substring(0, queryIndex))
        Return String.Equals(path.Substring(path.LastIndexOf("/"c) + 1), "articolo.aspx", StringComparison.OrdinalIgnoreCase)
    End Function

    ' Dopo un'aggiunta riuscita la scheda non deve mostrare ancora il messaggio rosso di un tentativo precedente
    ' (il ritorno e il RawUrl della pagina, che puo contenere cartfeedback=not-added).
    Private Shared Function WithoutCartFailureFlag(ByVal returnUrl As String) As String
        If String.IsNullOrEmpty(returnUrl) Then Return returnUrl
        Dim queryIndex As Integer = returnUrl.IndexOf("?"c)
        If queryIndex < 0 Then Return returnUrl
        Dim kept As New List(Of String)()
        For Each part As String In returnUrl.Substring(queryIndex + 1).Split("&"c)
            If part = String.Empty Then Continue For
            Dim name As String = part.Split("="c)(0)
            If String.Equals(HttpUtility.UrlDecode(name), "cartfeedback", StringComparison.OrdinalIgnoreCase) Then Continue For
            kept.Add(part)
        Next
        Dim path As String = returnUrl.Substring(0, queryIndex)
        Return If(kept.Count = 0, path, path & "?" & String.Join("&", kept))
    End Function

    ' La riga sotto la quantita esiste solo sulla scheda dello stesso articolo (articolo.aspx la controlla anche per variante).
    Private Shared Function IsPdpReturnFor(ByVal returnUrl As String, ByVal articleId As Integer) As Boolean
        If String.IsNullOrWhiteSpace(returnUrl) OrElse articleId <= 0 Then Return False
        Dim queryIndex As Integer = returnUrl.IndexOf("?"c)
        If queryIndex < 0 Then Return False
        Dim path As String = returnUrl.Substring(0, queryIndex)
        Dim fileName As String = path.Substring(path.LastIndexOf("/"c) + 1)
        If Not String.Equals(fileName, "articolo.aspx", StringComparison.OrdinalIgnoreCase) Then Return False
        Dim returnId As Integer
        Return Integer.TryParse(HttpUtility.ParseQueryString(returnUrl.Substring(queryIndex + 1))("id"), returnId) AndAlso
               returnId = articleId
    End Function

    Private Sub ClearCartFeedbackSession()
        Session.Remove("ks_cart_feedback_kind")
        Session.Remove("ks_cart_feedback_product_name")
        Session.Remove("ks_cart_feedback_article_id")
        Session.Remove("ks_cart_feedback_tcid")
        Session.Remove("ks_cart_feedback_count")
        Session.Remove("ks_cart_feedback_created_utc")
        Session.Remove(PdpQuantityUpdateFeedbackKey)
        Session.Remove(CartFeedbackOpenKey)
    End Sub

    Private Sub StoreSingleFeedback(ByVal result As CartStandardMutationResult, ByVal kind As String)
        Session("ks_cart_feedback_kind") = kind
        Session("ks_cart_feedback_product_name") = result.ProductName
        Session("ks_cart_feedback_article_id") = result.ArticleId
        Session("ks_cart_feedback_tcid") = result.TCId
        Session("ks_cart_feedback_count") = 1
        Session("ks_cart_feedback_created_utc") = DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)
    End Sub

    Private Sub RedirectIntentFailure(ByVal returnUrl As String,
                                      ByVal articleId As Integer,
                                      ByVal tcId As Integer,
                                      Optional ByVal message As String = "")
        If Not String.IsNullOrWhiteSpace(message) Then
            RedirectMutationFailure(ResolveUrl("~/carrello.aspx"), message)
        ElseIf articleId > 0 Then
            RedirectPdpFailure(articleId, tcId)
        Else
            RedirectMutationFailure(returnUrl, message)
        End If
    End Sub

    Private Shared Function IsRemovalOperation(ByVal operationType As String) As Boolean
        Return String.Equals(operationType, "cart-remove-row", StringComparison.Ordinal) OrElse
               String.Equals(operationType, "cart-clear", StringComparison.Ordinal)
    End Function

    Private Sub RedirectIntentOrRemovalFailure(ByVal returnUrl As String,
                                               ByVal operationType As String,
                                               ByVal articleId As Integer,
                                               ByVal tcId As Integer,
                                               ByVal recoveryCode As String,
                                               Optional ByVal legacyMessage As String = "")
        If IsRemovalOperation(operationType) Then
            RedirectRemovalOutcome(returnUrl, recoveryCode)
        Else
            If recoveryCode = "mutation_processing" AndAlso String.IsNullOrWhiteSpace(legacyMessage) Then
                legacyMessage = "Aggiornamento carrello in corso. Riprova tra poco."
            End If
            RedirectIntentFailure(returnUrl, articleId, tcId, legacyMessage)
        End If
    End Sub

    Private Sub RedirectRemovalOutcome(ByVal returnUrl As String, ByVal recoveryCode As String)
        Session.Remove(CartRecoveryCodeKey)
        Session.Remove(CartRecoveryCreatedUtcKey)
        If IsCartRecoveryTarget(returnUrl) Then
            Select Case recoveryCode
                Case "remove_ok", "clear_ok", "clear_already_empty", "cart_already_updated",
                     "mutation_failed", "mutation_indeterminate", "mutation_processing"
                    Session(CartRecoveryCodeKey) = recoveryCode
                    Session(CartRecoveryCreatedUtcKey) = DateTime.UtcNow.ToString("o", CultureInfo.InvariantCulture)
            End Select
        End If
        RedirectAfterPost(returnUrl)
    End Sub

    Private Function IsCartRecoveryTarget(ByVal returnUrl As String) As Boolean
        If String.IsNullOrWhiteSpace(returnUrl) OrElse Request.Url Is Nothing Then Return False
        Dim target As Uri = Nothing
        If Not Uri.TryCreate(Request.Url, returnUrl, target) OrElse target Is Nothing Then Return False
        Return String.Equals(target.Scheme, Request.Url.Scheme, StringComparison.OrdinalIgnoreCase) AndAlso
               String.Equals(target.Host, Request.Url.Host, StringComparison.OrdinalIgnoreCase) AndAlso
               target.Port = Request.Url.Port AndAlso
               String.Equals(target.AbsolutePath, ResolveUrl("~/carrello.aspx"), StringComparison.OrdinalIgnoreCase)
    End Function

    Private Sub RedirectPdpFailure(ByVal articleId As Integer,
                                   ByVal tcId As Integer,
                                   Optional ByVal feedback As String = "not-added")
        RedirectAfterPost(BuildPdpFailureReturnUrl(articleId, tcId, feedback))
    End Sub

    Private Sub RedirectMutationFailure(ByVal returnUrl As String,
                                        Optional ByVal message As String = "")
        Session(CartPriceRevalidationHelper.SessionMessageKey) =
            If(String.IsNullOrWhiteSpace(message), "Non è stato possibile aggiornare il carrello. Riprova.", message)
        RedirectAfterPost(returnUrl)
    End Sub

    Private Function BuildPdpFailureReturnUrl(ByVal articleId As Integer,
                                              ByVal tcId As Integer,
                                              ByVal feedback As String) As String
        Dim target As String = ResolveUrl("~/articolo.aspx") & "?id=" &
            articleId.ToString(CultureInfo.InvariantCulture)
        If tcId > 0 Then target &= "&TCid=" & tcId.ToString(CultureInfo.InvariantCulture)
        target &= "&cartfeedback=" & feedback
        Return target
    End Function

    Private Function ReadActionValue(ByVal actionValues As NameValueCollection,
                                     ByVal key As String) As String
        Dim directValue As String = Convert.ToString(Request.Form(key))
        If directValue <> String.Empty Then Return directValue
        If actionValues Is Nothing Then Return String.Empty
        Return Convert.ToString(actionValues(key))
    End Function

    Private Function IsSameOriginRequest() As Boolean
        Dim requestUri As Uri = Request.Url
        If requestUri Is Nothing Then Return False

        Dim originHeader As String = If(Request.Headers("Origin"), String.Empty).Trim()
        If originHeader <> String.Empty Then
            Dim originUri As Uri = Nothing
            Return Uri.TryCreate(originHeader, UriKind.Absolute, originUri) AndAlso SameOrigin(requestUri, originUri)
        End If

        Dim referrerUri As Uri = Request.UrlReferrer
        Return referrerUri IsNot Nothing AndAlso referrerUri.IsAbsoluteUri AndAlso SameOrigin(requestUri, referrerUri)
    End Function

    Private Function SameOrigin(ByVal first As Uri, ByVal second As Uri) As Boolean
        Return first IsNot Nothing AndAlso second IsNot Nothing AndAlso
               String.Equals(first.Scheme, second.Scheme, StringComparison.OrdinalIgnoreCase) AndAlso
               String.Equals(first.Host, second.Host, StringComparison.OrdinalIgnoreCase) AndAlso
               first.Port = second.Port
    End Function

    Private Sub RedirectAfterPost(ByVal returnUrl As String)
        Response.Clear()
        Response.StatusCode = 303
        Response.TrySkipIisCustomErrors = True
        Response.RedirectLocation = If(returnUrl <> String.Empty, returnUrl, "/articoli.aspx")
        Context.ApplicationInstance.CompleteRequest()
    End Sub

    Private Sub Reject(ByVal statusCode As Integer, ByVal message As String)
        Response.StatusCode = statusCode
        Response.TrySkipIisCustomErrors = True
        Response.ContentType = "text/plain"
        Response.Write(message)
        Context.ApplicationInstance.CompleteRequest()
    End Sub
End Class
