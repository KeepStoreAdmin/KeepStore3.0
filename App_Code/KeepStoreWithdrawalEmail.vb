Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-ONLINE-1A. Ricevuta al cliente e avviso al negozio: due e-mail distinte, sempre DOPO il salvataggio, ognuna col suo esito nella tabella recessi.
' L'avviso usa CONTACT_REQUEST: il destinatario e la casella del negozio del profilo di posta, mai un indirizzo scritto qui. Un errore di posta non annulla il recesso.
Public NotInheritable Class WithdrawalMailContext
    ' SOLO dati dell'azienda: lo stesso contesto serve anche agli invii rimasti indietro di altri clienti. Costo e collegamento si decidono per ogni ricevuta.
    Public Property ReturnTo As String = String.Empty
    Public Property CustomerPaysReturn As Boolean
    Public Property PageUrl As String = String.Empty
    Public Property LinesOf As Func(Of MySqlConnection, WithdrawalReceipt, List(Of KeepStoreEmailProductLine))
End Class

Public NotInheritable Class KeepStoreWithdrawalEmail
    Private Sub New()
    End Sub

    ' Spedisce quello che manca della ricevuta indicata e riprende al massimo due invii rimasti indietro. Non solleva mai errori.
    Public Shared Sub DeliverPending(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal includeOlder As Boolean, ByVal context As WithdrawalMailContext)
        DeliverPending(connection, receipt, brand, includeOlder, New TenantEmailDeliveryService(), DateTime.UtcNow, context)
    End Sub

    Friend Shared Sub DeliverPending(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal includeOlder As Boolean,
                                     ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime, Optional ByVal context As WithdrawalMailContext = Nothing)
        If receipt Is Nothing Then Return
        Try
            SendBoth(connection, receipt, brand, service, nowUtc, context)
            If includeOlder Then
                For Each older As WithdrawalReceipt In KeepStoreWithdrawal.LoadUndelivered(connection, receipt.CompanyId, receipt.Id, nowUtc)
                    SendBoth(connection, older, brand, service, nowUtc, context)
                Next
            End If
        Catch ex As Exception
            KeepStoreLog.Error("recesso", "result=failed code=WITHDRAWAL_EMAIL_FAILURE type=" & ex.GetType().Name & " id=" & receipt.Id.ToString(), Nothing, HttpContext.Current)
        End Try
    End Sub

    Private Shared Sub SendBoth(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime, ByVal context As WithdrawalMailContext)
        ' prima il negozio: se la posta si ferma a meta, chi deve gestire il recesso lo sa
        receipt.NoticeState = SendOne(connection, receipt, brand, True, receipt.NoticeState, service, nowUtc, context)
        receipt.ReceiptState = SendOne(connection, receipt, brand, False, receipt.ReceiptState, service, nowUtc, context)
    End Sub

    Private Shared Function SendOne(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal notice As Boolean, ByVal state As Integer,
                                    ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime, ByVal context As WithdrawalMailContext) As Integer
        If state <> KeepStoreWithdrawal.DeliveryPending AndAlso state <> KeepStoreWithdrawal.DeliveryFailed Then Return state
        If Not KeepStoreWithdrawal.ClaimDelivery(connection, receipt.Id, notice, nowUtc) Then Return state
        Dim sent As Boolean = False
        Try
            Dim rendered As KeepStoreEmailRenderResult = Render(receipt, brand, notice, context, ProductsOf(connection, receipt, context))
            Dim request As New TenantEmailDeliveryRequest() With {
                .AziendaId = receipt.CompanyId,
                .CorrelationId = "withdrawal-" & receipt.Id.ToString() & If(notice, "-shop", "-customer"),
                .Classification = If(notice, TenantEmailMessageClassifications.ContactRequest, TenantEmailMessageClassifications.WithdrawalReceipt),
                .Subject = If(notice, "Nuovo recesso dal sito: ordine n. ", "Conferma del tuo recesso: ordine n. ") & receipt.OrderNumber & " (" & receipt.Reference & ")",
                .HtmlBody = rendered.HtmlBody,
                .PlainTextBody = rendered.PlainTextBody
            }
            If notice Then
                request.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = receipt.Email})
            Else
                request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = receipt.Email})
            End If
            Dim result As EmailDeliveryResult = service.Deliver(request)
            sent = result IsNot Nothing AndAlso result.Status = EmailTransportOperationStatus.Succeeded
            If Not sent Then KeepStoreLog.Info("recesso", "result=failed code=" & If(result Is Nothing, "EMAIL_TRANSPORT_RESULT_NULL", result.Code) & " correlation=" & request.CorrelationId, HttpContext.Current)
        Catch ex As Exception
            KeepStoreLog.Error("recesso", "result=failed code=WITHDRAWAL_EMAIL_RENDER type=" & ex.GetType().Name & " id=" & receipt.Id.ToString(), Nothing, HttpContext.Current)
        End Try
        KeepStoreWithdrawal.MarkDelivery(connection, receipt.Id, notice, sent)
        Return If(sent, KeepStoreWithdrawal.DeliverySent, KeepStoreWithdrawal.DeliveryFailed)
    End Function

    ' Le foto sono un di piu: se la lettura non riesce l'e-mail parte col solo testo.
    Private Shared Function ProductsOf(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal context As WithdrawalMailContext) As List(Of KeepStoreEmailProductLine)
        If context Is Nothing OrElse context.LinesOf Is Nothing Then Return Nothing
        Try
            Return context.LinesOf(connection, receipt)
        Catch ex As Exception
            KeepStoreLog.Error("recesso", "result=failed code=WITHDRAWAL_EMAIL_LINES type=" & ex.GetType().Name & " id=" & receipt.Id.ToString(), Nothing, HttpContext.Current)
            Return Nothing
        End Try
    End Function

    Private Shared Function Item(ByVal label As String, ByVal value As String) As KeepStoreEmailInfoItem
        Return New KeepStoreEmailInfoItem() With {.Label = label, .Value = value}
    End Function

    Friend Shared Function Render(ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal notice As Boolean, Optional ByVal context As WithdrawalMailContext = Nothing,
                                  Optional ByVal products As List(Of KeepStoreEmailProductLine) = Nothing) As KeepStoreEmailRenderResult
        Dim it As CultureInfo = CultureInfo.GetCultureInfo("it-IT")
        Dim model As New KeepStoreEmailMessageModel()
        If brand IsNot Nothing Then model.Brand = brand
        model.HighlightItems.Add(Item("Recesso", receipt.Reference))
        model.HighlightItems.Add(Item("Ordine", "n. " & receipt.OrderNumber & " dell'anno " & receipt.OrderYear.ToString(CultureInfo.InvariantCulture)))
        model.HighlightItems.Add(Item("Inviato il", receipt.SentAt.ToString("dd/MM/yyyy", it) & " alle " & receipt.SentAt.ToString("HH:mm:ss", it)))
        If products IsNot Nothing AndAlso products.Count > 0 Then
            model.ProductLines.AddRange(products)
            model.ProductTableCaption = If(notice, "Quello che il cliente vuole restituire", "Quello che restituisci")
        End If
        If notice Then
            model.Title = "Nuovo recesso dal sito"
            model.StatusBadge = "Da gestire"
            model.Preheader = "Un cliente ha inviato una dichiarazione di recesso."
            model.Intro = KeepStoreWithdrawal.T("Un cliente ha inviato una dichiarazione di recesso dal sito. Il sito non ha cambiato ordine, giacenze o pagamenti: il rimborso lo fa il negozio, entro 14 giorni.")
            If receipt.Warnings.Length > 0 Then model.BodyLines.Add("Da controllare: " & receipt.Warnings & ".")
            model.BodyLines.Add("Rispondendo a questa e-mail scrivi al cliente.")
        Else
            model.Title = "Abbiamo ricevuto il tuo recesso"
            model.StatusBadge = "Recesso ricevuto"
            model.Preheader = "Conferma della dichiarazione di recesso " & receipt.Reference
            model.Intro = "Questa e-mail conferma che abbiamo ricevuto la tua dichiarazione di recesso. Conservala: riporta contenuto, data e ora di invio."
            Dim todo As New KeepStoreEmailInfoBlock() With {.Title = "Che cosa fare adesso"}
            todo.Items.Add(Item("1. Prepara il pacco", "metti dentro il numero " & receipt.Reference & "."))
            todo.Items.Add(Item("2. Rispedisci i prodotti", KeepStoreWithdrawal.T("se li hai gia` ricevuti, rispediscili o consegnali entro 14 giorni dalla data di questa dichiarazione.")))
            If context IsNot Nothing Then
                If context.ReturnTo.Length > 0 Then todo.Items.Add(Item("Indirizzo per la restituzione", context.ReturnTo))
                todo.Items.Add(Item("Spedizione", KeepStoreWithdrawal.ReturnCostText(receipt.ProductIssue, context.CustomerPaysReturn)))
            End If
            todo.Items.Add(Item("3. Conserva la prova di spedizione", "ti serve fino al rimborso."))
            todo.Items.Add(Item("Rimborso", "avviene con lo stesso mezzo di pagamento dell'ordine, salvo diverso accordo."))
            model.InfoBlocks.Add(todo)
            ' senza account la ricevuta non si riapre dal sito: nessun pulsante
            If context IsNot Nothing AndAlso context.PageUrl.Length > 0 AndAlso receipt.Origin = KeepStoreWithdrawal.OriginAccount Then
                model.ActionLink = New KeepStoreEmailActionLink() With {.Text = "Vedi e stampa la ricevuta", .Url = context.PageUrl & "?ricevuta=" & HttpUtility.UrlEncode(receipt.Reference)}
            End If
        End If
        ' la prova: il testo salvato, intero e senza ritocchi
        Dim block As New KeepStoreEmailInfoBlock() With {.Title = "Testo della dichiarazione"}
        For Each line As String In receipt.Text.Split(New Char() {ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
            If line.Trim().Length > 0 Then block.Items.Add(Item(Nothing, line.Trim()))
        Next
        model.InfoBlocks.Add(block)
        Return KeepStoreEmailRenderer.Render(model)
    End Function
End Class
