Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-ONLINE-1A. Recesso online: dichiarazioni nelle tabelle recessi e recessi_righe (script in docs/RECESSO_DB_SCRIPTS.md).
' Funzione spenta di serie: si accende per azienda con aziende_ecommerce.RecessoAttivo. Senza tabelle o colonne il sito resta com'era.
' Il sito NON tocca mai ordini, righe, giacenze, pagamenti o documenti: registra la dichiarazione, il negozio la gestisce dal gestionale.
' Il testo salvato (TestoRicevuta) non cambia piu: e la ricevuta che il cliente vede, stampa e riceve.
Public Enum WithdrawalOutcome
    Saved = 0
    AlreadySaved = 1
    Invalid = 2
    OrderNotFound = 3
    QuantityExceeded = 4
    Busy = 5
    Unavailable = 6
    LimitReached = 7
End Enum

Public NotInheritable Class WithdrawalSettings
    Public Property Active As Boolean
    Public Property CustomerPaysReturn As Boolean
    Public Property ReturnAddress As String = String.Empty
    Public Property Exclusions As String = String.Empty
End Class

Public NotInheritable Class WithdrawalLine
    Public Property RowId As Integer
    Public Property ArticleId As Integer
    Public Property VariantId As Integer
    Public Property Code As String
    Public Property Description As String
    Public Property Remaining As Decimal
    Public Property Quantity As Decimal
End Class

' Motivo impostato dal negozio (tabella recessi_motivi).
Public NotInheritable Class WithdrawalReason
    Public Property Id As Integer
    Public Property Label As String
    Public Property ProductIssue As Boolean
End Class

Public NotInheritable Class WithdrawalOrder
    Public Property DocumentId As Integer
    Public Property Number As Integer
    Public Property OrderYear As Integer
    Public Property OrderDate As DateTime
    Public Property StatusId As Integer
    Public Property HasVatNumber As Boolean
    Public Property Lines As New List(Of WithdrawalLine)()
End Class

Public NotInheritable Class WithdrawalReceipt
    Public Property Id As Integer
    Public Property CompanyId As Integer
    Public Property Reference As String
    Public Property SentAt As DateTime
    Public Property Text As String
    Public Property Email As String
    Public Property OrderNumber As String
    Public Property OrderYear As Integer
    Public Property StateId As Integer
    Public Property ReceiptState As Integer
    Public Property NoticeState As Integer
    Public Property Origin As Integer
    Public Property UtentiId As Long
    Public Property Warnings As String

    Public ReadOnly Property ProductIssue As Boolean
        Get
            Return Warnings IsNot Nothing AndAlso Warnings.Contains(KeepStoreWithdrawal.ProductIssueNote)
        End Get
    End Property
End Class

Public NotInheritable Class WithdrawalRequest
    Public Property RequestKey As String
    Public Property CustomerName As String
    Public Property Email As String
    Public Property Reason As String
    ' motivo scelto dall'elenco: -1 = "Altro motivo", 0 = nessuno. Il testo lo mette il server
    Public Property ReasonId As Integer
    Public Property ReasonLabel As String = String.Empty
    Public Property ProductIssue As Boolean
    Public Property DocumentId As Integer
    ' riga dell'ordine, quantita da restituire
    Public Property Quantities As New Dictionary(Of Integer, Decimal)()
    ' solo modulo senza accesso
    Public Property OrderNumber As String
    Public Property OrderYear As Integer
    Public Property ProductsText As String
End Class

Public NotInheritable Class WithdrawalResult
    Public Property Outcome As WithdrawalOutcome
    Public Property Receipt As WithdrawalReceipt
End Class

Public NotInheritable Class KeepStoreWithdrawal
    Public Const OriginAccount As Integer = 1
    Public Const OriginOpenForm As Integer = 2
    Public Const DeliveryPending As Integer = 0
    Public Const DeliverySent As Integer = 1
    Public Const DeliveryFailed As Integer = 2
    Public Const DeliveryNotPlanned As Integer = 3
    Public Const PageName As String = "recesso.aspx"
    Public Const OtherReasonId As Integer = -1
    Public Const OtherReasonLabel As String = "Altro motivo"
    Friend Const ProductIssueNote As String = "possibile garanzia: il cliente segnala un problema del prodotto"
    Private Const OrderDocumentType As Integer = 4
    Private Const MaxOpenFormsPerEmailHour As Integer = 5
    Private Const MaxOpenFormsPerCompanyHour As Integer = 60
    Private Const LockWaitSeconds As Integer = 5
    Private Const WebOrderSql As String = "(d.Ordine_Web = 1 OR d.OrigineOrdine = 'WEB')"
    Private Const ReceiptColumns As String = "id, AziendeId, Riferimento, DataTrasmissione, TestoRicevuta, EmailRicevuta, NumeroOrdine, AnnoOrdine, StatoId, RicevutaStato, AvvisoStato, Origine, UtentiId, Segnalazioni"

    Private Sub New()
    End Sub

    ' ---------------------------------------------------------------- impostazioni

    ' Usata da piede e condizioni a ogni pagina: stessa memoria di 2 minuti delle altre impostazioni del sito. Mai un errore: nel dubbio e spento.
    Public Shared Function IsActive(ByVal companyId As Integer) As Boolean
        Try
            Return KeepStoreSiteSettings.ValueFor(StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey() & "|recesso", companyId, AddressOf ReadActiveCompanies, DateTime.UtcNow) = "1"
        Catch
            Return False
        End Try
    End Function

    Private Shared Function ConfiguredConnection() As String
        Return ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
    End Function

    ' Attivo solo se ci sono anche le due tabelle: la lettura delle tabelle vuote (1 = 0) fallisce quando mancano.
    Private Shared Function ReadActiveCompanies() As Dictionary(Of Integer, String)
        Dim values As New Dictionary(Of Integer, String)()
        Using connection As New MySqlConnection(ConfiguredConnection())
            connection.Open()
            Using command As New MySqlCommand("SELECT e.AziendeId FROM aziende_ecommerce e WHERE e.RecessoAttivo = 1 " &
                                              "AND NOT EXISTS (SELECT 1 FROM recessi r JOIN recessi_righe g ON g.RecessiId = r.id WHERE 1 = 0)", connection)
                command.CommandTimeout = 5
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        values(reader.GetInt32(0)) = "1"
                    End While
                End Using
            End Using
        End Using
        Return values
    End Function

    ' Lettura vera, senza memoria, per la pagina del recesso e le condizioni. Database non allineato o errore = spento.
    Public Shared Function LoadSettings(ByVal companyId As Integer) As WithdrawalSettings
        Dim result As New WithdrawalSettings()
        If companyId <= 0 Then Return result
        Try
            Using connection As New MySqlConnection(ConfiguredConnection())
                connection.Open()
                Using command As New MySqlCommand("SELECT e.RecessoAttivo, e.RecessoSpeseCliente, e.RecessoIndirizzo, e.RecessoEsclusioni FROM aziende_ecommerce e WHERE e.AziendeId = @companyId " &
                                                  "AND NOT EXISTS (SELECT 1 FROM recessi r JOIN recessi_righe g ON g.RecessiId = r.id WHERE 1 = 0)", connection)
                    command.CommandTimeout = 5
                    command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                    Using reader As MySqlDataReader = command.ExecuteReader(CommandBehavior.SingleRow)
                        If reader.Read() Then
                            result.Active = ToInt(reader(0)) = 1
                            result.CustomerPaysReturn = ToInt(reader(1)) = 1
                            result.ReturnAddress = Clean(reader(2), 300, True)
                            result.Exclusions = Clean(reader(3), 4000, True)
                        End If
                    End Using
                End Using
            End Using
        Catch
            Return New WithdrawalSettings()
        End Try
        Return result
    End Function

    ' ---------------------------------------------------------------- testi

    ' Accenti scritti cosi perche il file resti in caratteri semplici, qualunque codifica usi chi lo compila.
    Friend Shared Function T(ByVal value As String) As String
        Return value.Replace("a`", ChrW(224)).Replace("e`", ChrW(232)).Replace("e'", ChrW(233)).Replace("o`", ChrW(242)).Replace("u`", ChrW(249)).Replace("i`", ChrW(236)).Replace("E`", ChrW(200))
    End Function

    ' Informazioni sul recesso, uguali nelle condizioni di vendita e nella pagina del recesso. Il costo del reso e a carico del cliente solo se l'azienda lo ha scelto.
    Public Shared Function InformationHtml(ByVal settings As WithdrawalSettings, ByVal companyName As String, ByVal address As String, ByVal email As String) As String
        If settings Is Nothing OrElse Not settings.Active Then Return String.Empty
        Dim shipTo As String = If(settings.ReturnAddress.Length > 0, settings.ReturnAddress, address)
        Dim sb As New StringBuilder()
        P(sb, "Se acquisti come consumatore hai diritto di recedere dal contratto entro 14 giorni, senza indicarne il motivo. Il termine scade dopo 14 giorni dal giorno in cui tu, o una persona da te indicata diversa dal corriere, ricevete i prodotti; se i prodotti dello stesso ordine arrivano separatamente, dal giorno in cui ricevete l'ultimo.")
        H(sb, "Come recedere")
        P(sb, "Usa la funzione <<Recedere dal contratto qui>> di questo sito, dal dettaglio dell'ordine o dal fondo di ogni pagina, e premi <<Conferma recesso>>: ricevi subito una conferma con contenuto, data e ora. Puoi recedere anche con una qualsiasi dichiarazione esplicita, per esempio per e-mail o per posta" &
              If(email.Length > 0, ", scrivendo a " & email, "") & ". Basta inviare la comunicazione prima che scada il termine.")
        H(sb, "Restituzione dei prodotti")
        P(sb, "Rispedisci o consegna i prodotti senza ritardo e comunque entro 14 giorni dal giorno in cui ci hai comunicato il recesso" & If(shipTo.Length > 0, ", a questo indirizzo: " & OneLine(shipTo), "") & ". " &
              If(settings.CustomerPaysReturn, "Il costo diretto della restituzione e` a tuo carico.", "Il costo della restituzione e` a nostro carico."))
        P(sb, "Rispondi solo della diminuzione di valore dei prodotti dovuta a un uso diverso da quello necessario per stabilirne natura, caratteristiche e funzionamento.")
        H(sb, "Rimborso")
        P(sb, "Ti rimborsiamo tutti i pagamenti ricevuti, comprese le spese di consegna standard, senza ritardo e comunque entro 14 giorni dal giorno in cui siamo informati del recesso, con lo stesso mezzo di pagamento usato per l'ordine, salvo diverso accordo e senza costi per te. Non sono rimborsati i costi aggiuntivi di una consegna diversa da quella standard. Possiamo trattenere il rimborso finche' non riceviamo i prodotti o la prova che li hai rispediti, se precedente.")
        H(sb, "Quando il recesso non si applica")
        P(sb, "Il recesso e` escluso nei casi previsti dall'articolo 59 del Codice del consumo, per esempio per i prodotti su misura o personalizzati, per quelli che rischiano di deteriorarsi e per i prodotti sigillati che non si prestano a essere restituiti per motivi igienici, se aperti dopo la consegna.")
        If settings.Exclusions.Length > 0 Then P(sb, settings.Exclusions)
        H(sb, "Modulo tipo di recesso")
        P(sb, "Se preferisci scriverci, puoi copiare questo testo: Destinatario: " & companyName & If(address.Length > 0, ", " & OneLine(address), "") & If(email.Length > 0, ", " & email, "") &
              ". Con la presente io notifico il recesso dal mio contratto di vendita dei seguenti prodotti: ... Ordinati il ... e ricevuti il ... Nome del consumatore: ... Indirizzo del consumatore: ... Firma (solo se il modulo e` su carta) e data: ...")
        Return sb.ToString()
    End Function

    Private Shared Sub P(ByVal sb As StringBuilder, ByVal value As String)
        sb.Append("<p>").Append(HttpUtility.HtmlEncode(T(value).Replace("<<", ChrW(171)).Replace(">>", ChrW(187))).Replace(vbLf, "<br />")).Append("</p>")
    End Sub

    Private Shared Sub H(ByVal sb As StringBuilder, ByVal value As String)
        sb.Append("<h3 class=""ks-withdrawal__info-title"">").Append(HttpUtility.HtmlEncode(T(value))).Append("</h3>")
    End Sub

    Private Shared Function OneLine(ByVal value As String) As String
        Return value.Replace(vbCr, "").Replace(vbLf, ", ")
    End Function

    ' Testo unico senza a capo strani: si salva, si mostra e si spedisce sempre codificato.
    Public Shared Function Clean(ByVal value As Object, ByVal maxLength As Integer, ByVal multiLine As Boolean) As String
        If value Is Nothing OrElse value Is DBNull.Value Then Return String.Empty
        Dim sb As New StringBuilder()
        For Each c As Char In Convert.ToString(value, CultureInfo.InvariantCulture).Replace(vbCrLf, vbLf).Replace(vbCr, vbLf)
            If c = ControlChars.Lf AndAlso multiLine Then
                sb.Append(c)
            ElseIf Char.IsControl(c) Then
                sb.Append(" "c)
            Else
                sb.Append(c)
            End If
        Next
        Dim text As String = sb.ToString().Trim()
        If text.Length > maxLength Then text = text.Substring(0, maxLength)
        If text.Length > 0 AndAlso Char.IsHighSurrogate(text(text.Length - 1)) Then text = text.Substring(0, text.Length - 1)
        Return text
    End Function

    ' Indirizzo operativo dell'azienda, su due righe; vuoto se manca. Usato quando il negozio non ha scritto un indirizzo apposito per i resi.
    Public Shared Function AddressOfCompany(ByVal tenant As StorefrontSeoTenantIdentity) As String
        If tenant Is Nothing OrElse tenant.LegalProfile Is Nothing OrElse tenant.LegalProfile.CompanyId <> tenant.CompanyId Then Return String.Empty
        Dim city As String = (tenant.LegalProfile.OperationalPostalCode & " " & tenant.LegalProfile.OperationalCity).Trim()
        If tenant.LegalProfile.OperationalProvince.Length > 0 Then city = (city & " (" & tenant.LegalProfile.OperationalProvince & ")").Trim()
        Return (tenant.LegalProfile.OperationalAddress & vbLf & city).Trim()
    End Function

    Public Shared Function IsEmail(ByVal value As String) As Boolean
        If String.IsNullOrEmpty(value) OrElse value.Length > 180 Then Return False
        ' un solo indirizzo: niente spazi, virgole, punti e virgola, parentesi o nomi accanto
        Return System.Text.RegularExpressions.Regex.IsMatch(value, "^[^@\s,;:<>()\[\]""\\]+@[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?\.[A-Za-z]{2,}\z", System.Text.RegularExpressions.RegexOptions.CultureInvariant, TimeSpan.FromMilliseconds(250))
    End Function

    Public Shared Function FormatQuantity(ByVal value As Decimal) As String
        Return value.ToString("0.###", CultureInfo.GetCultureInfo("it-IT"))
    End Function

    Public Shared Function StateLabel(ByVal stateId As Integer) As String
        Select Case stateId
            Case 2
                Return "Pacco arrivato"
            Case 3
                Return "Rimborsato"
            Case 4
                Return "Chiuso"
            Case Else
                Return "Ricevuto"
        End Select
    End Function

    ' ---------------------------------------------------------------- letture

    Public Shared Function LoadOrders(ByVal connection As MySqlConnection, ByVal identity As OrderStorefrontIdentity, ByVal limit As Integer) As List(Of WithdrawalOrder)
        Dim orders As New List(Of WithdrawalOrder)()
        If identity Is Nothing OrElse Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Return orders
        Using command As New MySqlCommand(HeaderSql("AND " & WebOrderSql & " ORDER BY d.id DESC LIMIT " & Math.Max(1, Math.Min(50, limit)).ToString(CultureInfo.InvariantCulture)), connection)
            AddOwner(command, identity)
            Using reader As MySqlDataReader = command.ExecuteReader()
                While reader.Read()
                    orders.Add(ReadHeader(reader))
                End While
            End Using
        End Using
        Return orders
    End Function

    ' L'ordine del cliente con le quantita che puo ancora restituire. Nothing = non esiste, non e suo o non e un ordine del sito.
    Public Shared Function LoadOrder(ByVal connection As MySqlConnection, ByVal identity As OrderStorefrontIdentity, ByVal documentId As Integer) As WithdrawalOrder
        If identity Is Nothing OrElse documentId <= 0 OrElse Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Return Nothing
        Return ReadOrder(connection, Nothing, identity, documentId, False)
    End Function

    Private Shared Function HeaderSql(ByVal tail As String) As String
        Return "SELECT d.id, d.NDocumento, d.Anno, d.DataDocumento, d.StatiId, d.Piva FROM documenti d WHERE d.UtentiId = @utentiId AND d.AziendeId = @companyId AND d.TipoDocumentiId = " &
               OrderDocumentType.ToString(CultureInfo.InvariantCulture) & " " & tail
    End Function

    Private Shared Sub AddOwner(ByVal command As MySqlCommand, ByVal identity As OrderStorefrontIdentity)
        command.Parameters.Add("@utentiId", MySqlDbType.Int64).Value = identity.UtentiId
        command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = identity.CompanyId
    End Sub

    ' Motivi da mostrare sul sito, nell'ordine deciso dal negozio. Se la tabella manca o e vuota resta il solo campo libero.
    Public Shared Function LoadReasons(ByVal connection As MySqlConnection, ByVal companyId As Integer) As List(Of WithdrawalReason)
        Dim items As New List(Of WithdrawalReason)()
        Try
            Using command As New MySqlCommand("SELECT id, Descrizione, ProblemaProdotto FROM recessi_motivi WHERE AziendeId = @companyId AND AbilitatoSito = 1 ORDER BY Ordinamento, id LIMIT 50", connection)
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        items.Add(New WithdrawalReason() With {.Id = ToInt(reader("id")), .Label = Clean(reader("Descrizione"), 100, False), .ProductIssue = ToInt(reader("ProblemaProdotto")) = 1})
                    End While
                End Using
            End Using
        Catch ex As MySqlException
            items.Clear()
        End Try
        Return items
    End Function

    ' Il testo del motivo viene dal database, solo se e di questa azienda. Un motivo sconosciuto si scarta: il recesso non si ferma mai per il motivo.
    ' Uno spento mentre il cliente compilava vale ancora: e quello che ha letto e scelto.
    Private Shared Sub ResolveReason(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal companyId As Integer, ByVal request As WithdrawalRequest)
        request.ReasonLabel = String.Empty
        request.ProductIssue = False
        If request.ReasonId = OtherReasonId Then request.ReasonLabel = OtherReasonLabel
        If request.ReasonId <= 0 Then Return
        Using command As New MySqlCommand("SELECT Descrizione, ProblemaProdotto FROM recessi_motivi WHERE id = @id AND AziendeId = @companyId", connection, transaction)
            command.Parameters.Add("@id", MySqlDbType.Int32).Value = request.ReasonId
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If reader.Read() Then
                    request.ReasonLabel = Clean(reader("Descrizione"), 100, False)
                    request.ProductIssue = ToInt(reader("ProblemaProdotto")) = 1
                Else
                    request.ReasonId = 0
                End If
            End Using
        End Using
    End Sub

    Private Shared Function AddIssueNote(ByVal notes As String, ByVal request As WithdrawalRequest) As String
        If Not request.ProductIssue Then Return notes
        Return If(notes.Length > 0, notes & "; ", String.Empty) & ProductIssueNote
    End Function

    Public Shared Function ReasonText(ByVal label As String, ByVal words As String) As String
        If String.IsNullOrEmpty(label) Then Return words
        Return If(String.IsNullOrEmpty(words), label, label & " - " & words)
    End Function

    Private Shared Function ReadHeader(ByVal reader As MySqlDataReader) As WithdrawalOrder
        Dim order As New WithdrawalOrder() With {
            .DocumentId = ToInt(reader("id")),
            .Number = ToInt(reader("NDocumento")),
            .OrderYear = ToInt(reader("Anno")),
            .StatusId = ToInt(reader("StatiId")),
            .HasVatNumber = Clean(reader("Piva"), 30, False).Length > 0
        }
        If reader("DataDocumento") IsNot DBNull.Value Then order.OrderDate = Convert.ToDateTime(reader("DataDocumento"), CultureInfo.InvariantCulture)
        If order.OrderYear <= 0 AndAlso order.OrderDate > DateTime.MinValue Then order.OrderYear = order.OrderDate.Year
        Return order
    End Function

    ' Con lockOrder la PRIMA lettura della transazione e il blocco sull'ordine: chi arriva dopo aspetta qui e poi vede le quantita aggiornate.
    Private Shared Function ReadOrder(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal identity As OrderStorefrontIdentity,
                                      ByVal documentId As Integer, ByVal lockOrder As Boolean) As WithdrawalOrder
        Dim order As WithdrawalOrder = Nothing
        Using command As New MySqlCommand(HeaderSql("AND d.id = @documentId AND " & WebOrderSql & If(lockOrder, " FOR UPDATE", "")), connection, transaction)
            AddOwner(command, identity)
            command.Parameters.Add("@documentId", MySqlDbType.Int32).Value = documentId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return Nothing
                order = ReadHeader(reader)
            End Using
        End Using
        Using command As New MySqlCommand("SELECT r.id, r.ArticoliId, r.TCid, r.Codice, r.Descrizione1, r.Qnt, COALESCE((SELECT SUM(g.Quantita) FROM recessi_righe g WHERE g.DocumentiRigheId = r.id), 0) + " &
                                          "COALESCE((SELECT SUM(b.Quantita) FROM recessi_righe b WHERE b.RigaOrdineId = r.id AND NOT (b.DocumentiRigheId <=> r.id)), 0) AS Dichiarata " &
                                          "FROM documentirighe r WHERE r.DocumentiId = @documentId AND r.ArticoliId > 0 AND r.Qnt > 0 AND COALESCE(r.TipoRiga, 'A') = 'A' ORDER BY r.id", connection, transaction)
            command.Parameters.Add("@documentId", MySqlDbType.Int32).Value = documentId
            Using reader As MySqlDataReader = command.ExecuteReader()
                While reader.Read()
                    Dim ordered As Decimal = Math.Round(Convert.ToDecimal(reader("Qnt"), CultureInfo.InvariantCulture), 3)
                    order.Lines.Add(New WithdrawalLine() With {
                        .RowId = ToInt(reader("id")),
                        .ArticleId = ToInt(reader("ArticoliId")),
                        .VariantId = ToInt(reader("TCid")),
                        .Code = Clean(reader("Codice"), 100, False),
                        .Description = Clean(reader("Descrizione1"), 255, False),
                        .Remaining = Math.Max(0D, ordered - Convert.ToDecimal(reader("Dichiarata"), CultureInfo.InvariantCulture))
                    })
                End While
            End Using
        End Using
        Return order
    End Function

    ' Le ricevute di un ordine, per il suo proprietario (dettaglio dell'ordine).
    Public Shared Function LoadForOrder(ByVal connection As MySqlConnection, ByVal identity As OrderStorefrontIdentity, ByVal documentId As Integer) As List(Of WithdrawalReceipt)
        If identity Is Nothing OrElse Not identity.IsComplete Then Return New List(Of WithdrawalReceipt)()
        Using command As New MySqlCommand("SELECT " & ReceiptColumns & " FROM recessi WHERE DocumentiId = @documentId AND UtentiId = @utentiId AND AziendeId = @companyId AND Origine IN (1, 2) ORDER BY id DESC", connection)
            AddOwner(command, identity)
            command.Parameters.Add("@documentId", MySqlDbType.Int32).Value = documentId
            Return ReadReceipts(command)
        End Using
    End Function

    ' La ricevuta si apre con l'id tenuto nella sessione di chi l'ha appena inviata, oppure dal proprietario col riferimento. Mai solo col riferimento.
    Public Shared Function LoadReceipt(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal receiptId As Integer) As WithdrawalReceipt
        Using command As New MySqlCommand("SELECT " & ReceiptColumns & " FROM recessi WHERE id = @id AND AziendeId = @companyId AND Origine IN (1, 2)", connection)
            command.Parameters.Add("@id", MySqlDbType.Int32).Value = receiptId
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            Return FirstOrNothing(ReadReceipts(command))
        End Using
    End Function

    Public Shared Function LoadOwnedReceipt(ByVal connection As MySqlConnection, ByVal identity As OrderStorefrontIdentity, ByVal reference As String) As WithdrawalReceipt
        If identity Is Nothing OrElse Not OrderStorefrontContext.VerifyAccount(connection, Nothing, identity) Then Return Nothing
        Using command As New MySqlCommand("SELECT " & ReceiptColumns & " FROM recessi WHERE Riferimento = @reference AND UtentiId = @utentiId AND AziendeId = @companyId AND Origine IN (1, 2)", connection)
            AddOwner(command, identity)
            command.Parameters.Add("@reference", MySqlDbType.VarChar).Value = Clean(reference, 20, False)
            Return FirstOrNothing(ReadReceipts(command))
        End Using
    End Function

    Private Shared Function FirstOrNothing(ByVal items As List(Of WithdrawalReceipt)) As WithdrawalReceipt
        Return If(items.Count = 0, Nothing, items(0))
    End Function

    Private Shared Function ReadReceipts(ByVal command As MySqlCommand) As List(Of WithdrawalReceipt)
        Dim items As New List(Of WithdrawalReceipt)()
        Using reader As MySqlDataReader = command.ExecuteReader()
            While reader.Read()
                items.Add(New WithdrawalReceipt() With {
                    .Id = ToInt(reader("id")), .CompanyId = ToInt(reader("AziendeId")), .Reference = Convert.ToString(reader("Riferimento"), CultureInfo.InvariantCulture),
                    .SentAt = Convert.ToDateTime(reader("DataTrasmissione"), CultureInfo.InvariantCulture), .Text = Convert.ToString(reader("TestoRicevuta"), CultureInfo.InvariantCulture),
                    .Email = Convert.ToString(reader("EmailRicevuta"), CultureInfo.InvariantCulture), .OrderNumber = Convert.ToString(reader("NumeroOrdine"), CultureInfo.InvariantCulture),
                    .OrderYear = ToInt(reader("AnnoOrdine")), .StateId = ToInt(reader("StatoId")), .ReceiptState = ToInt(reader("RicevutaStato")), .NoticeState = ToInt(reader("AvvisoStato")),
                    .Origin = ToInt(reader("Origine")), .UtentiId = ToInt(reader("UtentiId")), .Warnings = Clean(reader("Segnalazioni"), 500, False)
                })
            End While
        End Using
        Return items
    End Function

    ' ---------------------------------------------------------------- invio

    Public Shared Function NewRequestKey() As String
        Return Guid.NewGuid().ToString("N")
    End Function

    Public Shared Function OpenConfigured() As MySqlConnection
        Dim connection As New MySqlConnection(ConfiguredConnection())
        Try
            connection.Open()
        Catch
            connection.Dispose()
            Throw
        End Try
        Return connection
    End Function

    ' Cliente collegato: dichiarazione sulle righe del suo ordine.
    Public Shared Function SaveForAccount(ByVal connection As MySqlConnection, ByVal identity As OrderStorefrontIdentity, ByVal companyName As String,
                                          ByVal request As WithdrawalRequest, ByVal nowUtc As DateTime) As WithdrawalResult
        If identity Is Nothing OrElse Not Normalize(request) OrElse request.DocumentId <= 0 OrElse request.Quantities.Count = 0 Then Return Fail(WithdrawalOutcome.Invalid)
        Try
            Execute(connection, Nothing, "SET SESSION innodb_lock_wait_timeout = " & LockWaitSeconds.ToString(CultureInfo.InvariantCulture))
            Using transaction As MySqlTransaction = connection.BeginTransaction(IsolationLevel.RepeatableRead)
                Dim order As WithdrawalOrder = ReadOrder(connection, transaction, identity, request.DocumentId, True)
                If order Is Nothing OrElse Not OrderStorefrontContext.VerifyAccount(connection, transaction, identity) Then Return Fail(WithdrawalOutcome.OrderNotFound)

                ' prima la richiesta gia salvata (doppio clic, ritorno indietro), poi le quantita: l'ultimo pezzo gia dichiarato non e un errore
                Dim existing As WithdrawalReceipt = FindByKey(connection, transaction, identity.CompanyId, request.RequestKey)
                If existing IsNot Nothing Then
                    If existing.UtentiId <> identity.UtentiId Then Return Fail(WithdrawalOutcome.Invalid)
                    Return Done(WithdrawalOutcome.AlreadySaved, existing)
                End If

                Dim chosen As New List(Of WithdrawalLine)()
                For Each pair As KeyValuePair(Of Integer, Decimal) In request.Quantities
                    Dim rowId As Integer = pair.Key
                    Dim line As WithdrawalLine = order.Lines.Find(Function(x) x.RowId = rowId)
                    If line Is Nothing OrElse pair.Value <= 0D OrElse pair.Value <> Math.Round(pair.Value, 3) Then Return Fail(WithdrawalOutcome.Invalid)
                    If pair.Value > line.Remaining Then Return Fail(WithdrawalOutcome.QuantityExceeded)
                    line.Quantity = pair.Value
                    chosen.Add(line)
                Next
                chosen.Sort(Function(a, b) a.RowId.CompareTo(b.RowId))

                Dim products As New StringBuilder()
                For Each line As WithdrawalLine In chosen
                    products.Append(vbLf).Append("- ").Append(FormatQuantity(line.Quantity)).Append(" x ").Append(line.Description)
                    If line.Code.Length > 0 Then products.Append(" (codice ").Append(line.Code).Append(")")
                Next
                ResolveReason(connection, transaction, identity.CompanyId, request)
                Dim receipt As WithdrawalReceipt = BuildReceipt(identity.CompanyId, companyName, request, order.Number.ToString(CultureInfo.InvariantCulture), order.OrderYear, order.OrderDate, products.ToString(), nowUtc)
                receipt.Origin = OriginAccount
                receipt.UtentiId = identity.UtentiId
                receipt.ReceiptState = DeliveryPending
                receipt.Warnings = AddIssueNote(Warnings(order, nowUtc), request)
                Insert(connection, transaction, receipt, request, order.DocumentId, nowUtc)
                For Each line As WithdrawalLine In chosen
                    Using command As New MySqlCommand("INSERT INTO recessi_righe (RecessiId, DocumentiRigheId, ArticoliId, TCId, Codice, Descrizione, Quantita) VALUES (@recessiId, @rowId, @articleId, @variantId, @code, @description, @quantity)", connection, transaction)
                        command.Parameters.Add("@recessiId", MySqlDbType.Int32).Value = receipt.Id
                        command.Parameters.Add("@rowId", MySqlDbType.Int32).Value = line.RowId
                        command.Parameters.Add("@articleId", MySqlDbType.Int32).Value = line.ArticleId
                        command.Parameters.Add("@variantId", MySqlDbType.Int32).Value = line.VariantId
                        command.Parameters.Add("@code", MySqlDbType.VarChar).Value = line.Code
                        command.Parameters.Add("@description", MySqlDbType.VarChar).Value = line.Description
                        command.Parameters.Add("@quantity", MySqlDbType.Decimal).Value = line.Quantity
                        command.ExecuteNonQuery()
                    End Using
                Next
                transaction.Commit()
                Return Done(WithdrawalOutcome.Saved, receipt)
            End Using
        Catch ex As MySqlException
            Return Fail(Classify(ex))
        Finally
            ' la connessione torna nel gruppo condiviso: l'attesa breve non deve restare a chi la usa dopo
            Try
                Execute(connection, Nothing, "SET SESSION innodb_lock_wait_timeout = DEFAULT")
            Catch
            End Try
        End Try
    End Function

    ' Senza accesso: si registra sempre quello che la persona dichiara, senza legarlo a un ordine e senza dire se l'ordine esiste.
    ' La ricevuta parte per e-mail solo se numero, anno ed e-mail sono quelli di un ordine dell'azienda: nessuna posta a indirizzi di estranei.
    Public Shared Function SaveOpenForm(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal companyName As String,
                                        ByVal request As WithdrawalRequest, ByVal nowUtc As DateTime) As WithdrawalResult
        If companyId <= 0 OrElse Not Normalize(request) OrElse request.OrderNumber.Length = 0 OrElse request.ProductsText.Length = 0 OrElse
           request.OrderYear < 2000 OrElse request.OrderYear > nowUtc.Year + 1 Then Return Fail(WithdrawalOutcome.Invalid)
        Try
            Dim existing As WithdrawalReceipt = FindByKey(connection, Nothing, companyId, request.RequestKey)
            If existing IsNot Nothing Then Return If(existing.Origin = OriginOpenForm, Done(WithdrawalOutcome.AlreadySaved, existing), Fail(WithdrawalOutcome.Invalid))
            If CountOpenForms(connection, companyId, request.Email, nowUtc) >= MaxOpenFormsPerEmailHour OrElse
               CountOpenForms(connection, companyId, Nothing, nowUtc) >= MaxOpenFormsPerCompanyHour Then Return Fail(WithdrawalOutcome.LimitReached)

            Dim recognized As Boolean = MatchesOrder(connection, companyId, request)
            ResolveReason(connection, Nothing, companyId, request)
            Dim receipt As WithdrawalReceipt = BuildReceipt(companyId, companyName, request, request.OrderNumber, request.OrderYear, DateTime.MinValue, vbLf & request.ProductsText, nowUtc)
            receipt.Origin = OriginOpenForm
            receipt.ReceiptState = If(recognized, DeliveryPending, DeliveryNotPlanned)
            receipt.Warnings = AddIssueNote(If(recognized, "Inviata senza accesso: numero, anno ed e-mail corrispondono a un ordine, verificare", "Inviata senza accesso: ordine non riconosciuto, verificare e rispondere al cliente"), request)
            Using transaction As MySqlTransaction = connection.BeginTransaction()
                Insert(connection, transaction, receipt, request, 0, nowUtc)
                transaction.Commit()
            End Using
            Return Done(WithdrawalOutcome.Saved, receipt)
        Catch ex As MySqlException When ex.Number = 1062
            Dim existing As WithdrawalReceipt = FindByKey(connection, Nothing, companyId, request.RequestKey)
            If existing IsNot Nothing AndAlso existing.Origin = OriginOpenForm Then Return Done(WithdrawalOutcome.AlreadySaved, existing)
            Return Fail(WithdrawalOutcome.Busy)
        Catch ex As MySqlException
            Return Fail(Classify(ex))
        End Try
    End Function

    Private Shared Function Normalize(ByVal request As WithdrawalRequest) As Boolean
        If request Is Nothing Then Return False
        Dim key As Guid
        If Not Guid.TryParseExact(request.RequestKey, "N", key) Then Return False
        request.CustomerName = Clean(request.CustomerName, 120, False)
        request.Email = Clean(request.Email, 200, False)
        request.Reason = Clean(request.Reason, 1000, True)
        request.OrderNumber = Clean(request.OrderNumber, 30, False).TrimStart("#"c).Trim()
        request.ProductsText = Clean(request.ProductsText, 2000, True)
        Return request.CustomerName.Length > 0 AndAlso IsEmail(request.Email)
    End Function

    Private Shared Function MatchesOrder(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal request As WithdrawalRequest) As Boolean
        Dim number As Integer
        If Not Integer.TryParse(request.OrderNumber, NumberStyles.None, CultureInfo.InvariantCulture, number) OrElse number <= 0 Then Return False
        Using command As New MySqlCommand("SELECT COUNT(*) FROM documenti d JOIN utenti u ON u.Id = d.UtentiId AND u.AziendeId = d.AziendeId WHERE d.TipoDocumentiId = 4 AND d.AziendeId = @companyId " &
                                          "AND d.NDocumento = @number AND d.Anno = @year AND LOWER(u.Email) = LOWER(@email)", connection)
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            command.Parameters.Add("@number", MySqlDbType.Int32).Value = number
            command.Parameters.Add("@year", MySqlDbType.Int32).Value = request.OrderYear
            command.Parameters.Add("@email", MySqlDbType.VarChar).Value = request.Email
            Return ToInt(command.ExecuteScalar()) = 1
        End Using
    End Function

    Private Shared Function CountOpenForms(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal email As String, ByVal nowUtc As DateTime) As Integer
        Using command As New MySqlCommand("SELECT COUNT(*) FROM recessi WHERE AziendeId = @companyId AND Origine = 2 AND DataTrasmissioneUtc > @since" & If(email Is Nothing, "", " AND EmailRicevuta = @email"), connection)
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            command.Parameters.Add("@since", MySqlDbType.DateTime).Value = nowUtc.AddHours(-1)
            If email IsNot Nothing Then command.Parameters.Add("@email", MySqlDbType.VarChar).Value = email
            Return ToInt(command.ExecuteScalar())
        End Using
    End Function

    Private Shared Function FindByKey(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal companyId As Integer, ByVal key As String) As WithdrawalReceipt
        Using command As New MySqlCommand("SELECT " & ReceiptColumns & " FROM recessi WHERE AziendeId = @companyId AND ChiaveRichiesta = @key", connection, transaction)
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            command.Parameters.Add("@key", MySqlDbType.VarChar).Value = key
            Return FirstOrNothing(ReadReceipts(command))
        End Using
    End Function

    ' Note per il negozio: non fermano mai la dichiarazione.
    Private Shared Function Warnings(ByVal order As WithdrawalOrder, ByVal nowUtc As DateTime) As String
        Dim items As New List(Of String)()
        If order.HasVatNumber Then items.Add("ordine con partita IVA")
        If order.StatusId = 3 Then items.Add("ordine annullato")
        If order.StatusId = 1 OrElse order.StatusId = 2 OrElse order.StatusId = 6 Then items.Add("ordine non ancora spedito")
        If order.OrderDate > DateTime.MinValue AndAlso (nowUtc.Date - order.OrderDate.Date).TotalDays > 14 Then items.Add(T("sono passati piu` di 14 giorni dalla data dell'ordine: controllare la data di consegna"))
        Return String.Join("; ", items.ToArray())
    End Function

    Friend Shared Function ToItalianTime(ByVal valueUtc As DateTime) As DateTime
        Return TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(valueUtc, DateTimeKind.Utc), TimeZoneInfo.FindSystemTimeZoneById("W. Europe Standard Time"))
    End Function

    Private Shared Function BuildReceipt(ByVal companyId As Integer, ByVal companyName As String, ByVal request As WithdrawalRequest, ByVal number As String, ByVal orderYear As Integer,
                                         ByVal orderDate As DateTime, ByVal products As String, ByVal nowUtc As DateTime) As WithdrawalReceipt
        Dim it As CultureInfo = CultureInfo.GetCultureInfo("it-IT")
        Dim sentAt As DateTime = ToItalianTime(nowUtc)
        sentAt = New DateTime(sentAt.Year, sentAt.Month, sentAt.Day, sentAt.Hour, sentAt.Minute, sentAt.Second)
        Dim reference As String = NewReference()
        Dim sb As New StringBuilder()
        sb.Append("Dichiarazione di recesso ").Append(reference)
        sb.Append(vbLf).Append("Inviata il ").Append(sentAt.ToString("dd/MM/yyyy", it)).Append(" alle ").Append(sentAt.ToString("HH:mm:ss", it)).Append(" (ora italiana)")
        sb.Append(vbLf).Append("Destinatario: ").Append(companyName)
        sb.Append(vbLf).Append(vbLf).Append("Con la presente notifico il recesso dal contratto di vendita relativo all'ordine n. ").Append(number)
        If orderDate > DateTime.MinValue Then
            sb.Append(" del ").Append(orderDate.ToString("dd/MM/yyyy", it))
        Else
            sb.Append(" dell'anno ").Append(orderYear.ToString(CultureInfo.InvariantCulture))
        End If
        sb.Append(", per questi prodotti:").Append(products)
        sb.Append(vbLf).Append(vbLf).Append("Nome: ").Append(request.CustomerName)
        sb.Append(vbLf).Append("E-mail per la conferma: ").Append(request.Email)
        Dim reason As String = ReasonText(request.ReasonLabel, request.Reason)
        If reason.Length > 0 Then sb.Append(vbLf).Append("Motivo (facoltativo): ").Append(reason)
        Return New WithdrawalReceipt() With {
            .CompanyId = companyId, .Reference = reference, .SentAt = sentAt, .Text = sb.ToString(), .Email = request.Email, .OrderNumber = number, .OrderYear = orderYear,
            .StateId = 1, .NoticeState = DeliveryPending
        }
    End Function

    ' Dieci caratteri casuali senza lettere e cifre che si confondono: non dice quanti recessi ha il negozio e non si indovina.
    Private Shared Function NewReference() As String
        Const alphabet As String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        Dim bytes(9) As Byte
        Using random As RandomNumberGenerator = RandomNumberGenerator.Create()
            random.GetBytes(bytes)
        End Using
        Dim sb As New StringBuilder("R-")
        For i As Integer = 0 To 9
            If i = 5 Then sb.Append("-"c)
            sb.Append(alphabet(bytes(i) And 31))
        Next
        Return sb.ToString()
    End Function

    Private Shared Sub Insert(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal receipt As WithdrawalReceipt, ByVal request As WithdrawalRequest,
                              ByVal documentId As Integer, ByVal nowUtc As DateTime)
        Using command As New MySqlCommand("INSERT INTO recessi (AziendeId, ChiaveRichiesta, Riferimento, Origine, DocumentiId, UtentiId, NumeroOrdine, AnnoOrdine, Nome, EmailRicevuta, ProdottiDichiarati, RecessiMotiviId, MotivoDescrizione, Motivo, " &
                                          "TestoRicevuta, ImprontaTesto, DataTrasmissione, DataTrasmissioneUtc, StatoId, Segnalazioni, RicevutaStato, AvvisoStato) VALUES (@companyId, @key, @reference, @origin, @documentId, @utentiId, @number, " &
                                          "@year, @name, @email, @products, @reasonId, @reasonLabel, @reason, @text, @hash, @sentAt, @sentUtc, 1, @warnings, @receiptState, 0)", connection, transaction)
            With command.Parameters
                .Add("@companyId", MySqlDbType.Int32).Value = receipt.CompanyId
                .Add("@key", MySqlDbType.VarChar).Value = request.RequestKey
                .Add("@reference", MySqlDbType.VarChar).Value = receipt.Reference
                .Add("@origin", MySqlDbType.Int32).Value = receipt.Origin
                .Add("@documentId", MySqlDbType.Int32).Value = If(documentId > 0, CObj(documentId), DBNull.Value)
                .Add("@utentiId", MySqlDbType.Int32).Value = If(receipt.UtentiId > 0, CObj(receipt.UtentiId), DBNull.Value)
                .Add("@number", MySqlDbType.VarChar).Value = receipt.OrderNumber
                .Add("@year", MySqlDbType.Int32).Value = receipt.OrderYear
                .Add("@name", MySqlDbType.VarChar).Value = request.CustomerName
                .Add("@email", MySqlDbType.VarChar).Value = request.Email
                .Add("@products", MySqlDbType.Text).Value = If(receipt.Origin = OriginOpenForm, CObj(request.ProductsText), DBNull.Value)
                .Add("@reasonId", MySqlDbType.Int32).Value = If(request.ReasonId > 0, CObj(request.ReasonId), DBNull.Value)
                .Add("@reasonLabel", MySqlDbType.VarChar).Value = If(request.ReasonLabel.Length > 0, CObj(request.ReasonLabel), DBNull.Value)
                .Add("@reason", MySqlDbType.VarChar).Value = If(request.Reason.Length > 0, CObj(request.Reason), DBNull.Value)
                .Add("@text", MySqlDbType.Text).Value = receipt.Text
                .Add("@hash", MySqlDbType.VarChar).Value = Fingerprint(receipt.Text)
                .Add("@sentAt", MySqlDbType.DateTime).Value = receipt.SentAt
                .Add("@sentUtc", MySqlDbType.DateTime).Value = nowUtc
                .Add("@warnings", MySqlDbType.VarChar).Value = If(receipt.Warnings.Length > 0, CObj(receipt.Warnings), DBNull.Value)
                .Add("@receiptState", MySqlDbType.Int32).Value = receipt.ReceiptState
            End With
            command.ExecuteNonQuery()
            receipt.Id = Convert.ToInt32(command.LastInsertedId, CultureInfo.InvariantCulture)
        End Using
    End Sub

    Private Shared Function Fingerprint(ByVal value As String) As String
        Using sha As SHA256 = SHA256.Create()
            Return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(value))).Replace("-", "").ToLowerInvariant()
        End Using
    End Function

    Private Shared Function Classify(ByVal ex As MySqlException) As WithdrawalOutcome
        Select Case ex.Number
            Case 1205, 1213
                Return WithdrawalOutcome.Busy
            Case Else
                Return WithdrawalOutcome.Unavailable
        End Select
    End Function

    ' ---------------------------------------------------------------- consegna della ricevuta e dell'avviso

    ' Prende in carico UN invio: due richieste insieme non spediscono due volte, e fra un tentativo e l'altro passa almeno un minuto.
    Public Shared Function ClaimDelivery(ByVal connection As MySqlConnection, ByVal receiptId As Integer, ByVal notice As Boolean, ByVal nowUtc As DateTime) As Boolean
        Dim c As String = If(notice, "Avviso", "Ricevuta")
        Using command As New MySqlCommand("UPDATE recessi SET " & c & "Tentativi = " & c & "Tentativi + 1, " & c & "Data = @now WHERE id = @id AND " & c & "Stato IN (0, 2) AND " & c & "Tentativi < 10 AND (" & c & "Data IS NULL OR " & c & "Data <= @before)", connection)
            command.Parameters.Add("@id", MySqlDbType.Int32).Value = receiptId
            command.Parameters.Add("@now", MySqlDbType.DateTime).Value = nowUtc
            command.Parameters.Add("@before", MySqlDbType.DateTime).Value = nowUtc.AddSeconds(-60)
            Return command.ExecuteNonQuery() = 1
        End Using
    End Function

    Public Shared Sub MarkDelivery(ByVal connection As MySqlConnection, ByVal receiptId As Integer, ByVal notice As Boolean, ByVal sent As Boolean)
        Dim c As String = If(notice, "Avviso", "Ricevuta")
        Execute(connection, Nothing, "UPDATE recessi SET " & c & "Stato = " & If(sent, "1", "2") & " WHERE id = " & receiptId.ToString(CultureInfo.InvariantCulture) & " AND " & c & "Stato IN (0, 2)")
    End Sub

    ' Invii rimasti indietro (posta ferma, sito riavviato subito dopo il salvataggio): li riprende il recesso successivo della stessa azienda.
    Public Shared Function LoadUndelivered(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal exceptId As Integer, ByVal nowUtc As DateTime) As List(Of WithdrawalReceipt)
        Using command As New MySqlCommand("SELECT " & ReceiptColumns & " FROM recessi WHERE AziendeId = @companyId AND Origine IN (1, 2) AND id <> @exceptId AND DataTrasmissioneUtc BETWEEN @since AND @before AND " &
                                          "((AvvisoStato IN (0, 2) AND AvvisoTentativi < 10) OR (RicevutaStato IN (0, 2) AND RicevutaTentativi < 10)) ORDER BY id LIMIT 2", connection)
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            command.Parameters.Add("@exceptId", MySqlDbType.Int32).Value = exceptId
            command.Parameters.Add("@since", MySqlDbType.DateTime).Value = nowUtc.AddDays(-30)
            command.Parameters.Add("@before", MySqlDbType.DateTime).Value = nowUtc.AddMinutes(-2)
            Return ReadReceipts(command)
        End Using
    End Function

    ' ---------------------------------------------------------------- servizio

    Private Shared Sub Execute(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal sql As String)
        Using command As New MySqlCommand(sql, connection, transaction)
            command.ExecuteNonQuery()
        End Using
    End Sub

    Private Shared Function ToInt(ByVal value As Object) As Integer
        If value Is Nothing OrElse value Is DBNull.Value Then Return 0
        Return Convert.ToInt32(value, CultureInfo.InvariantCulture)
    End Function

    Private Shared Function Fail(ByVal outcome As WithdrawalOutcome) As WithdrawalResult
        Return New WithdrawalResult() With {.Outcome = outcome}
    End Function

    Private Shared Function Done(ByVal outcome As WithdrawalOutcome, ByVal receipt As WithdrawalReceipt) As WithdrawalResult
        Return New WithdrawalResult() With {.Outcome = outcome, .Receipt = receipt}
    End Function
End Class
