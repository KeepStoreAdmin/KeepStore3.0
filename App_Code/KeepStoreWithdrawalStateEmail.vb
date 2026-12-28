Option Strict On
Option Explicit On

Imports System
Imports System.Data
Imports System.Globalization
Imports System.Text.RegularExpressions
Imports System.Web
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-STATE-EMAIL-1A. Le due e-mail che il negozio decide dal gestionale: pacco arrivato e rimborso registrato.
' Il gestionale scrive 0 (da inviare) in recessi insieme al passo del reso; qui si prende una sola volta (0 -> 4) e si spedisce. Niente ritentativi da soli:
' un'e-mail di cui non si sa l'esito resta 4 e decide l'operatore, cosi il cliente non la riceve due volte.
Public NotInheritable Class KeepStoreWithdrawalStateEmail
    Public Const ResultSent As String = "inviata"
    Public Const ResultNotSent As String = "non_partita"
    Public Const ResultUncertain As String = "incerta"
    ' uguale per un riferimento sconosciuto e per un reso che non ha niente da spedire: chi prova a caso non impara niente
    Public Const ResultNothing As String = "niente"
    Public Const ResultTestSite As String = "solo_sito_vero"
    Public Const ResultNotReady As String = "non_pronto"
    Public Const ResultError As String = "errore"
    Friend Const InProgress As Integer = 4
    Private Const RefundPrefix As String = "RimborsoEmail"
    Private Const ArrivalPrefix As String = "ArrivoEmail"

    Private NotInheritable Class Pending
        Public Id As Integer
        Public Refund As Boolean
        Public Reference As String
        Public Email As String
        Public OrderNumber As String
        Public OrderYear As Integer
        Public Day As DateTime?
        Public Amount As Decimal
    End Class

    Private Sub New()
    End Sub

    ' connection aperta; companyId e l'azienda dell'host, mai dalla richiesta.
    Public Shared Function Execute(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal reference As String, ByVal brand As KeepStoreEmailBrandInfo,
                                   ByVal service As ITenantEmailDeliveryService, ByVal nowUtc As DateTime) As String
        Try
            If companyId <= 0 OrElse service Is Nothing OrElse Not Regex.IsMatch(If(reference, String.Empty), "\AR-[A-Z0-9]{5}-[A-Z0-9]{5}\z") Then Return ResultNothing
            ' la colonna tiene i secondi: la presa si riconosce dalla stessa data
            Dim claim As New DateTime(nowUtc.Year, nowUtc.Month, nowUtc.Day, nowUtc.Hour, nowUtc.Minute, nowUtc.Second)
            Dim item As Pending = Take(connection, companyId, reference, True, claim)
            If item Is Nothing Then item = Take(connection, companyId, reference, False, claim)
            If item Is Nothing Then Return ResultNothing
            Dim state As Integer = Send(item, companyId, brand, service)
            If state <> InProgress Then Close(connection, item, claim, state)
            Return If(state = KeepStoreWithdrawal.DeliverySent, ResultSent, If(state = KeepStoreWithdrawal.DeliveryFailed, ResultNotSent, ResultUncertain))
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            Return ResultNotReady
        Catch ex As Exception
            KeepStoreLog.Error("recesso-stato", "result=failed type=" & ex.GetType().Name, Nothing, HttpContext.Current)
            Return ResultError
        End Try
    End Function

    ' Un solo UPDATE decide: passo ancora giusto, stessa azienda, mai un reso al banco. Senza accesso serve un ordine collegato con la stessa e-mail:
    ' un indirizzo scritto da un estraneo non riceve niente.
    Private Shared Function Take(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal reference As String, ByVal refund As Boolean, ByVal claim As DateTime) As Pending
        Dim prefix As String = If(refund, RefundPrefix, ArrivalPrefix)
        Using transaction As MySqlTransaction = connection.BeginTransaction()
            Using command As New MySqlCommand("UPDATE recessi r SET r." & prefix & "Stato = 4, r." & prefix & "Data = @claim WHERE r.AziendeId = @companyId AND r.Riferimento = @reference AND r." & prefix & "Stato = 0 AND " &
                                              If(refund, "r.StatoId IN (3, 4) AND r.DataRimborso IS NOT NULL AND COALESCE(r.EsitoId, 1) = 1", "r.StatoId = 2") &
                                              " AND (r.Origine = 1 OR (r.Origine = 2 AND EXISTS (SELECT 1 FROM documenti d JOIN utenti u ON u.Id = d.UtentiId AND u.AziendeId = d.AziendeId " &
                                              "WHERE d.id = r.DocumentiId AND d.AziendeId = r.AziendeId AND d.TipoDocumentiId = 4 " &
                                              "AND CONVERT(LOWER(TRIM(u.Email)) USING utf8mb4) COLLATE utf8mb4_bin = CONVERT(LOWER(TRIM(r.EmailRicevuta)) USING utf8mb4) COLLATE utf8mb4_bin)))", connection, transaction)
                AddOwner(command, companyId, reference)
                command.Parameters.Add("@claim", MySqlDbType.DateTime).Value = claim
                If command.ExecuteNonQuery() <> 1 Then
                    transaction.Rollback()
                    Return Nothing
                End If
            End Using
            Dim item As New Pending() With {.Refund = refund, .Reference = reference}
            Using command As New MySqlCommand("SELECT id, EmailRicevuta, NumeroOrdine, AnnoOrdine, " & If(refund, "DataRimborso", "DataPaccoArrivato") & " AS Giorno, Importo FROM recessi WHERE AziendeId = @companyId AND Riferimento = @reference", connection, transaction)
                AddOwner(command, companyId, reference)
                Using reader As MySqlDataReader = command.ExecuteReader()
                    reader.Read()
                    item.Id = Convert.ToInt32(reader("id"), CultureInfo.InvariantCulture)
                    item.Email = Convert.ToString(reader("EmailRicevuta"), CultureInfo.InvariantCulture).Trim()
                    item.OrderNumber = Convert.ToString(reader("NumeroOrdine"), CultureInfo.InvariantCulture)
                    If Not IsDBNull(reader("AnnoOrdine")) Then item.OrderYear = Convert.ToInt32(reader("AnnoOrdine"), CultureInfo.InvariantCulture)
                    If Not IsDBNull(reader("Giorno")) Then item.Day = Convert.ToDateTime(reader("Giorno"), CultureInfo.InvariantCulture)
                    If Not IsDBNull(reader("Importo")) Then item.Amount = Convert.ToDecimal(reader("Importo"), CultureInfo.InvariantCulture)
                End Using
            End Using
            transaction.Commit()
            Return item
        End Using
    End Function

    Private Shared Sub AddOwner(ByVal command As MySqlCommand, ByVal companyId As Integer, ByVal reference As String)
        command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
        command.Parameters.Add("@reference", MySqlDbType.VarChar).Value = reference
    End Sub

    ' 1 partita, 2 di sicuro non partita, 4 non si sa.
    Private Shared Function Send(ByVal item As Pending, ByVal companyId As Integer, ByVal brand As KeepStoreEmailBrandInfo, ByVal service As ITenantEmailDeliveryService) As Integer
        Dim request As TenantEmailDeliveryRequest
        Try
            Dim rendered As KeepStoreEmailRenderResult = Render(item, brand)
            request = New TenantEmailDeliveryRequest() With {
                .AziendaId = companyId,
                .CorrelationId = "withdrawal-" & item.Id.ToString(CultureInfo.InvariantCulture) & If(item.Refund, "-refund", "-arrival"),
                .Classification = TenantEmailMessageClassifications.WithdrawalReceipt,
                .Subject = If(item.Refund, "Rimborso registrato: reso ", "Pacco ricevuto: reso ") & item.Reference,
                .HtmlBody = rendered.HtmlBody,
                .PlainTextBody = rendered.PlainTextBody
            }
            request.ToRecipients.Add(New TenantEmailRecipient() With {.Address = item.Email})
        Catch ex As Exception
            KeepStoreLog.Error("recesso-stato", "result=failed code=RENDER type=" & ex.GetType().Name & " id=" & item.Id.ToString(CultureInfo.InvariantCulture), Nothing, HttpContext.Current)
            Return KeepStoreWithdrawal.DeliveryFailed
        End Try
        Dim result As EmailDeliveryResult = Nothing
        Try
            result = service.Deliver(request)
        Catch ex As Exception
            KeepStoreLog.Error("recesso-stato", "result=uncertain type=" & ex.GetType().Name & " correlation=" & request.CorrelationId, Nothing, HttpContext.Current)
        End Try
        Dim state As Integer = StateOf(result)
        If state <> KeepStoreWithdrawal.DeliverySent Then
            KeepStoreLog.Info("recesso-stato", "result=" & If(state = InProgress, "uncertain", "failed") & " code=" & If(result Is Nothing, "NONE", result.Code) & " correlation=" & request.CorrelationId, HttpContext.Current)
        End If
        Return state
    End Function

    ' Cominciata la spedizione, solo un rifiuto detto dal server e sicuro: dopo un'attesa scaduta il messaggio potrebbe essere partito.
    Friend Shared Function StateOf(ByVal result As EmailDeliveryResult) As Integer
        If result Is Nothing Then Return InProgress
        If result.Status = EmailTransportOperationStatus.Succeeded Then Return KeepStoreWithdrawal.DeliverySent
        If result.Code = "EMAIL_FACADE_FAILURE" OrElse (result.Phase = "message-send" AndAlso result.Code <> "SMTP_COMMAND_REJECTED") Then Return InProgress
        Return KeepStoreWithdrawal.DeliveryFailed
    End Function

    Private Shared Sub Close(ByVal connection As MySqlConnection, ByVal item As Pending, ByVal claim As DateTime, ByVal state As Integer)
        Dim prefix As String = If(item.Refund, RefundPrefix, ArrivalPrefix)
        Using command As New MySqlCommand("UPDATE recessi SET " & prefix & "Stato = @state WHERE id = @id AND " & prefix & "Stato = 4 AND " & prefix & "Data = @claim", connection)
            command.Parameters.Add("@state", MySqlDbType.Int32).Value = state
            command.Parameters.Add("@id", MySqlDbType.Int32).Value = item.Id
            command.Parameters.Add("@claim", MySqlDbType.DateTime).Value = claim
            command.ExecuteNonQuery()
        End Using
    End Sub

    ' Solo quello che il negozio ha registrato: nessuna promessa sul rimborso, sul mezzo di pagamento o sui tempi della banca. Mai motivo, note o dichiarazione.
    Private Shared Function Render(ByVal item As Pending, ByVal brand As KeepStoreEmailBrandInfo) As KeepStoreEmailRenderResult
        Dim it As CultureInfo = CultureInfo.GetCultureInfo("it-IT")
        Dim model As New KeepStoreEmailMessageModel()
        If brand IsNot Nothing Then model.Brand = brand
        model.HighlightItems.Add(Info("Reso", item.Reference))
        If Not String.IsNullOrEmpty(item.OrderNumber) Then model.HighlightItems.Add(Info("Ordine", "n. " & item.OrderNumber & If(item.OrderYear > 0, " del " & item.OrderYear.ToString(CultureInfo.InvariantCulture), String.Empty)))
        If item.Day.HasValue Then model.HighlightItems.Add(Info(If(item.Refund, "Rimborso registrato il", "Pacco arrivato il"), item.Day.Value.ToString("dd/MM/yyyy", it)))
        If item.Refund Then
            If item.Amount > 0D Then model.HighlightItems.Add(Info("Importo", KeepStoreWithdrawal.T(item.Amount.ToString("N2", it) & " euro")))
            model.Title = "Rimborso registrato"
            model.StatusBadge = "Rimborso registrato"
            model.Preheader = "Il negozio ha registrato il rimborso del reso " & item.Reference
            model.Intro = "Il negozio ha registrato il rimborso del tuo reso."
            model.BodyLines.Add(KeepStoreWithdrawal.T("Il tempo per vedere l'accredito puo` cambiare secondo il mezzo di pagamento."))
        Else
            model.Title = "Abbiamo ricevuto il tuo pacco"
            model.StatusBadge = "Pacco ricevuto"
            model.Preheader = "Il pacco del reso " & item.Reference & KeepStoreWithdrawal.T(" e` arrivato al negozio.")
            model.Intro = KeepStoreWithdrawal.T("Il pacco del tuo reso e` arrivato al negozio.")
            model.BodyLines.Add("Adesso controlliamo i prodotti. Non devi fare altro.")
        End If
        model.BodyLines.Add("Se hai domande, scrivici e indica il numero del reso.")
        Return KeepStoreEmailRenderer.Render(model)
    End Function

    Private Shared Function Info(ByVal label As String, ByVal value As String) As KeepStoreEmailInfoItem
        Return New KeepStoreEmailInfoItem() With {.Label = label, .Value = value}
    End Function
End Class
