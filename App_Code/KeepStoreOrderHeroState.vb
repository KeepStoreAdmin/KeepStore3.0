Option Strict On
Option Explicit On

Imports System
Imports System.Globalization

' ORDER-DETAIL-PAYMENT-HERO-1A: intestazione del dettaglio ordine (icona, badge, titolo, testo, avviso al ritorno dal pagamento) dai
' soli dati del documento nel database: Pagato, StatoPagamentoWeb, StatiId. La querystring (ndoc, payreturn) decide solo il saluto
' dopo l'ordine e SE mostrare l'avviso, mai l'esito del pagamento. Precedenza (testi approvati dal PO il 12/12/2026):
' ordine annullato (StatiId 3) > pagato (Pagato=1 o stato 2) > non riuscito (3) > annullato dal cliente (4) > da confermare (1 o
' Pagato=2 «in sospeso» del gestionale) > da completare (5) > metodo offline (0, come prima) > valore sconosciuto (neutro).
' Stati scritti dal sito: 0 offline, 1 da pagare online / incasso in corso / PayPal PENDING, 2 pagato, 3 non riuscito, 4 annullato,
' 5 pagamento successivo disponibile (ordine.aspx.vb). Testi costanti gia in HTML (entita per le lettere accentate).
Public NotInheritable Class KeepStoreOrderHeroState
    Public Const KindCancelled As String = "cancelled"
    Public Const KindPaid As String = "paid"
    Public Const KindFailed As String = "failed"
    Public Const KindPaymentCancelled As String = "payment-cancelled"
    Public Const KindToConfirm As String = "to-confirm"
    Public Const KindToComplete As String = "to-complete"
    Public Const KindOffline As String = "offline"
    Public Const KindUnknown As String = "unknown"

    Private Const OrderCancelledStatusId As Integer = 3
    Private Const NoticeOk As String = "Pagamento ricevuto dal gateway. Stiamo verificando la conferma automatica: lo stato dell'ordine verra' aggiornato a breve."
    Private Const NoticeNotCompleted As String = "Pagamento non completato. Controlla lo stato dell'ordine; se hai bisogno di assistenza, contattaci."
    Private Const NoticeNotConfirmed As String = "Il pagamento non risulta ancora confermato. Controlla lo stato dell'ordine; se hai bisogno di assistenza, contattaci."
    Private Const NoticePaid As String = "Pagamento ricevuto: l'ordine risulta pagato."

    Public ReadOnly Kind As String
    Public ReadOnly CssClass As String
    Public ReadOnly IconHtml As String
    Public ReadOnly BadgeHtml As String
    Public ReadOnly TitleHtml As String
    Public ReadOnly TextHtml As String

    Private Sub New(kind As String, cssClass As String, iconHtml As String, badgeHtml As String, titleHtml As String, textHtml As String)
        Me.Kind = kind
        Me.CssClass = cssClass
        Me.IconHtml = iconHtml
        Me.BadgeHtml = badgeHtml
        Me.TitleHtml = titleHtml
        Me.TextHtml = textHtml
    End Sub

    Public Shared Function Resolve(pagato As Object, statoPagamentoWeb As Object, statiId As Object, postOrderContext As Boolean) As KeepStoreOrderHeroState
        Dim paidFlag As Integer = ToInt(pagato, 0)
        Dim state As Integer = ToInt(statoPagamentoWeb, -1)
        Dim orderStatus As Integer = ToInt(statiId, 0)
        Dim thanksTitle As String = If(postOrderContext, "Grazie per il tuo ordine", "Dettaglio ordine")

        If orderStatus = OrderCancelledStatusId Then
            Return New KeepStoreOrderHeroState(KindCancelled, "is-cancelled", "&#10005;", "Ordine annullato", "Ordine annullato",
                "Questo ordine &egrave; stato annullato e non verr&agrave; elaborato. Per chiarimenti contattaci.")
        End If
        If paidFlag = 1 OrElse state = 2 Then
            Return New KeepStoreOrderHeroState(KindPaid, "is-paid", "&#10003;", If(postOrderContext, "Ordine confermato", "Riepilogo ordine"), thanksTitle,
                "Abbiamo ricevuto il pagamento. Trovi qui riepilogo, indirizzi, stato e tracking.")
        End If
        If state = 3 Then
            Return New KeepStoreOrderHeroState(KindFailed, "is-failed", "!", "Pagamento non riuscito", "Pagamento non riuscito",
                "Il pagamento non &egrave; andato a buon fine: l'ordine non risulta pagato.")
        End If
        If state = 4 Then
            Return New KeepStoreOrderHeroState(KindPaymentCancelled, "is-failed", "!", "Pagamento annullato", "Pagamento annullato",
                "Il pagamento &egrave; stato annullato: l'ordine non risulta pagato.")
        End If
        If state = 1 OrElse paidFlag = 2 Then
            Return New KeepStoreOrderHeroState(KindToConfirm, "is-pending", "&#9684;", "Pagamento da confermare", thanksTitle,
                "Il pagamento non risulta ancora confermato. Se hai gi&agrave; pagato, lo stato si aggiorner&agrave; appena riceviamo la conferma.")
        End If
        If state = 5 Then
            Return New KeepStoreOrderHeroState(KindToComplete, "is-pending", "&#9684;", "Pagamento da completare", thanksTitle,
                "L'ordine &egrave; registrato e non risulta ancora pagato.")
        End If
        If state = 0 Then
            Return New KeepStoreOrderHeroState(KindOffline, "is-paid", "&#10003;", If(postOrderContext, "Ordine confermato", "Riepilogo ordine"), thanksTitle,
                If(postOrderContext, "Il tuo ordine e stato registrato. Ti invieremo aggiornamenti appena disponibili.",
                   "Consulta i dettagli del documento, lo stato pagamento e le informazioni di spedizione."))
        End If
        Return New KeepStoreOrderHeroState(KindUnknown, "is-neutral", "i", "Riepilogo ordine", "Dettaglio ordine",
            "Controlla lo stato del pagamento qui sotto.")
    End Function

    ' Avviso al ritorno dal pagamento: payreturn decide solo se mostrarlo (ok o ko); il testo segue lo stato del database.
    ' Nessun avviso = Nothing. warning = True per lo stile di attenzione.
    Public Function PayReturnNotice(payReturn As String, ByRef warning As Boolean) As String
        warning = False
        Dim value As String = If(payReturn, String.Empty).Trim()
        Dim isOk As Boolean = String.Equals(value, "ok", StringComparison.OrdinalIgnoreCase)
        Dim isKo As Boolean = String.Equals(value, "ko", StringComparison.OrdinalIgnoreCase)
        If Not isOk AndAlso Not isKo Then Return Nothing
        Select Case Kind
            Case KindCancelled
                Return Nothing
            Case KindPaid
                Return NoticePaid
            Case KindFailed, KindPaymentCancelled
                warning = True
                Return NoticeNotCompleted
            Case Else
                If isOk Then Return NoticeOk
                warning = True
                Return NoticeNotConfirmed
        End Select
    End Function

    Private Shared Function ToInt(value As Object, fallback As Integer) As Integer
        If value Is Nothing OrElse TypeOf value Is DBNull Then Return fallback
        Dim parsed As Integer
        If Integer.TryParse(Convert.ToString(value, CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, parsed) Then Return parsed
        Return fallback
    End Function
End Class
