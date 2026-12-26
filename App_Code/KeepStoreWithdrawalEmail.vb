Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Web
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-ONLINE-1A. Ricevuta al cliente e avviso al negozio: due e-mail distinte, sempre DOPO il salvataggio, ognuna col suo esito nella tabella recessi.
' L'avviso usa CONTACT_REQUEST: il destinatario e la casella del negozio del profilo di posta, mai un indirizzo scritto qui. Un errore di posta non annulla il recesso.
Public NotInheritable Class KeepStoreWithdrawalEmail
    Private Sub New()
    End Sub

    ' Spedisce quello che manca della ricevuta indicata e riprende al massimo due invii rimasti indietro. Non solleva mai errori.
    Public Shared Sub DeliverPending(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal includeOlder As Boolean)
        DeliverPending(connection, receipt, brand, includeOlder, New TenantEmailDeliveryService(), DateTime.UtcNow)
    End Sub

    Friend Shared Sub DeliverPending(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal includeOlder As Boolean,
                                     ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime)
        If receipt Is Nothing Then Return
        Try
            SendBoth(connection, receipt, brand, service, nowUtc)
            If includeOlder Then
                For Each older As WithdrawalReceipt In KeepStoreWithdrawal.LoadUndelivered(connection, receipt.CompanyId, receipt.Id, nowUtc)
                    SendBoth(connection, older, brand, service, nowUtc)
                Next
            End If
        Catch ex As Exception
            KeepStoreLog.Error("recesso", "result=failed code=WITHDRAWAL_EMAIL_FAILURE type=" & ex.GetType().Name & " id=" & receipt.Id.ToString(), Nothing, HttpContext.Current)
        End Try
    End Sub

    Private Shared Sub SendBoth(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime)
        ' prima il negozio: se la posta si ferma a meta, chi deve gestire il recesso lo sa
        receipt.NoticeState = SendOne(connection, receipt, brand, True, receipt.NoticeState, service, nowUtc)
        receipt.ReceiptState = SendOne(connection, receipt, brand, False, receipt.ReceiptState, service, nowUtc)
    End Sub

    Private Shared Function SendOne(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal notice As Boolean, ByVal state As Integer,
                                    ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime) As Integer
        If state <> KeepStoreWithdrawal.DeliveryPending AndAlso state <> KeepStoreWithdrawal.DeliveryFailed Then Return state
        If Not KeepStoreWithdrawal.ClaimDelivery(connection, receipt.Id, notice, nowUtc) Then Return state
        Dim sent As Boolean = False
        Try
            Dim rendered As KeepStoreEmailRenderResult = Render(receipt, brand, notice)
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

    Friend Shared Function Render(ByVal receipt As WithdrawalReceipt, ByVal brand As KeepStoreEmailBrandInfo, ByVal notice As Boolean) As KeepStoreEmailRenderResult
        Dim model As New KeepStoreEmailMessageModel()
        If brand IsNot Nothing Then model.Brand = brand
        Dim block As New KeepStoreEmailInfoBlock() With {.Title = "Testo della dichiarazione"}
        For Each line As String In receipt.Text.Split(New Char() {ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
            If line.Trim().Length > 0 Then block.Items.Add(New KeepStoreEmailInfoItem() With {.Value = line.Trim()})
        Next
        model.InfoBlocks.Add(block)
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
            model.BodyLines.Add(KeepStoreWithdrawal.T("Se hai gia` ricevuto i prodotti, rispediscili o consegnali entro 14 giorni dalla data di questa dichiarazione."))
            model.BodyLines.Add("Il rimborso avviene con lo stesso mezzo di pagamento dell'ordine, salvo diverso accordo.")
        End If
        Return KeepStoreEmailRenderer.Render(model)
    End Function
End Class
