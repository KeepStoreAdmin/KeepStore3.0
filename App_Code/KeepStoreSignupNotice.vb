Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-SIGNUP-NOTICES-1A: avviso al negozio quando qualcuno si iscrive. La scelta sta in aziende_ecommerce, una riga per azienda, e la scrive il gestionale.
' Si spedisce PRIMA della conferma al cliente: se parte, la conferma non porta piu la copia nascosta al negozio; in ogni altro caso tutto resta com'era.
' Un errore qui non riguarda mai l'iscrizione, che e gia scritta. Nel registro solo codici: mai nomi o indirizzi.

Public NotInheritable Class KeepStoreSignupNoticeSettings
    ' 0 = nessuno, 1 = chi va approvato, 2 = ogni azienda o ente, 3 = tutti
    Public Property Choice As Integer
    ' Vuoto = casella del negozio (ReplyTo del profilo di posta)
    Public Property Address As String = String.Empty
End Class

Public NotInheritable Class KeepStoreSignupInfo
    Public Property CustomerType As RegistrationCustomerType
    Public Property CanOrder As Integer
    Public Property Name As String
    Public Property VatNumber As String
    Public Property City As String
    Public Property Phone As String
    Public Property Email As String
End Class

Public NotInheritable Class KeepStoreSignupNotice
    Private Const MaxText As Integer = 120
    Private Shared ReadOnly SharedLimiter As New KeepStoreSignupNoticeLimiter()

    Private Sub New()
    End Sub

    ' Vero solo se l'avviso e partito davvero.
    Public Shared Function Send(ByVal context As HttpContext, ByVal companyId As Integer, ByVal info As KeepStoreSignupInfo) As Boolean
        Try
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
            ' L'iscrizione e di un'azienda, la posta e di quella del sito aperto: se non coincidono non si spedisce.
            If tenant Is Nothing OrElse companyId <= 0 OrElse tenant.CompanyId <> companyId Then Return False
            Return Send(New TenantEmailDeliveryService(), SharedLimiter, companyId, Load(companyId), KeepStoreAccountSecurityNotice.BrandOf(tenant), info, DateTime.UtcNow)
        Catch ex As Exception
            Record("FAILED", ex.GetType().Name)
            Return False
        End Try
    End Function

    Friend Shared Function Send(ByVal service As ITenantEmailDeliveryService, ByVal limiter As KeepStoreSignupNoticeLimiter, ByVal companyId As Integer,
                                ByVal settings As KeepStoreSignupNoticeSettings, ByVal brand As KeepStoreEmailBrandInfo, ByVal info As KeepStoreSignupInfo, ByVal nowUtc As DateTime) As Boolean
        Try
            If companyId <= 0 OrElse settings Is Nothing OrElse info Is Nothing OrElse Not Covers(settings.Choice, info) Then Return False
            Dim target As String = If(settings.Address, String.Empty).Trim()
            If target.Length > 0 AndAlso target.IndexOf("@"c) <= 0 Then Return Record("ADDRESS_INVALID", String.Empty)
            If Not limiter.TryReserve(companyId, nowUtc) Then Return Record("COMPANY_LIMIT", String.Empty)

            Dim rendered As KeepStoreEmailRenderResult = Render(brand, info)
            Dim message As New TenantEmailDeliveryRequest() With {
                .AziendaId = companyId,
                .CorrelationId = "signup-" & Guid.NewGuid().ToString("N"),
                .Classification = TenantEmailMessageClassifications.AdministrativeNotification,
                .Subject = If(info.CanOrder = 0, "Nuova iscrizione da approvare", "Nuova iscrizione al sito"),
                .HtmlBody = rendered.HtmlBody,
                .PlainTextBody = rendered.PlainTextBody
            }
            If target.Length > 0 Then message.ToRecipients.Add(New TenantEmailRecipient() With {.Address = target, .DisplayName = String.Empty})
            message.ReplyToRecipients.Add(New TenantEmailRecipient() With {.Address = If(info.Email, String.Empty).Trim(), .DisplayName = String.Empty})
            Dim result As EmailDeliveryResult = service.Deliver(message)
            If result IsNot Nothing AndAlso result.Status = EmailTransportOperationStatus.Succeeded Then Return True
            Return Record("FAILED", If(result Is Nothing, "NULL", result.Code))
        Catch ex As Exception
            Return Record("FAILED", ex.GetType().Name)
        End Try
    End Function

    ' Azienda o ente = il tipo di cliente scelto nel modulo, come per listino e IVA: una partita IVA scritta da un privato non basta.
    Friend Shared Function Covers(ByVal choice As Integer, ByVal info As KeepStoreSignupInfo) As Boolean
        Select Case choice
            Case 1 : Return info.CanOrder = 0
            Case 2 : Return info.CustomerType = RegistrationCustomerType.Company OrElse info.CustomerType = RegistrationCustomerType.PublicBody
            Case 3 : Return True
            Case Else : Return False
        End Select
    End Function

    ' Colonne o tabella assenti = database non ancora allineato: nessun avviso, come sempre.
    Private Shared Function Load(ByVal companyId As Integer) As KeepStoreSignupNoticeSettings
        Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            Return Load(connection, companyId)
        End Using
    End Function

    Friend Shared Function Load(ByVal connection As MySqlConnection, ByVal companyId As Integer) As KeepStoreSignupNoticeSettings
        Try
            Using command As New MySqlCommand("SELECT AvvisoIscrizione, AvvisoIscrizioneEmail FROM aziende_ecommerce WHERE AziendeId = @companyId", connection)
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                Using reader As MySqlDataReader = command.ExecuteReader(CommandBehavior.SingleRow)
                    If Not reader.Read() Then Return Nothing
                    Return New KeepStoreSignupNoticeSettings() With {
                        .Choice = Convert.ToInt32(reader.GetValue(0), CultureInfo.InvariantCulture),
                        .Address = If(reader.IsDBNull(1), String.Empty, Convert.ToString(reader.GetValue(1), CultureInfo.InvariantCulture))}
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            Return Nothing
        End Try
    End Function

    Private Shared Function Render(ByVal brand As KeepStoreEmailBrandInfo, ByVal info As KeepStoreSignupInfo) As KeepStoreEmailRenderResult
        Dim toApprove As Boolean = info.CanOrder = 0
        Dim model As New KeepStoreEmailMessageModel()
        model.Brand = If(brand, New KeepStoreEmailBrandInfo())
        model.Title = If(toApprove, "Un nuovo cliente aspetta la tua approvazione", "Un nuovo cliente si " & ChrW(232) & " iscritto")
        model.StatusBadge = If(toApprove, "Da approvare", "Nuovo cliente")
        model.Preheader = "Nuova iscrizione dal sito."
        model.Intro = If(toApprove, "Finch" & ChrW(233) & " non lo approvi non pu" & ChrW(242) & " ordinare. Nel gestionale apri Pannello del sito, pagina " & ChrW(171) & "Da fare" & ChrW(187) & ".",
                         "Pu" & ChrW(242) & " gi" & ChrW(224) & " ordinare: non devi fare nulla.")
        Dim block As New KeepStoreEmailInfoBlock()
        block.Title = "Chi si " & ChrW(232) & " iscritto"
        Add(block, "Nome", info.Name)
        Add(block, "Tipo", If(info.CustomerType = RegistrationCustomerType.Company, "Azienda", If(info.CustomerType = RegistrationCustomerType.PublicBody, "Pubblica Amministrazione", "Privato")))
        Add(block, "Partita IVA", info.VatNumber)
        Add(block, "Citt" & ChrW(224), info.City)
        Add(block, "Telefono", info.Phone)
        Add(block, "E-mail", info.Email)
        model.InfoBlocks.Add(block)
        model.FooterNote = "Dati scritti da chi si " & ChrW(232) & " iscritto, non ancora controllati. Se rispondi, scrivi a lui."
        Return KeepStoreEmailRenderer.Render(model)
    End Function

    Private Shared Sub Add(ByVal block As KeepStoreEmailInfoBlock, ByVal label As String, ByVal value As String)
        Dim text As String = OneLine(value)
        If text.Length > 0 Then block.Items.Add(New KeepStoreEmailInfoItem() With {.Label = label, .Value = text})
    End Sub

    ' Una riga sola, senza caratteri invisibili che cambiano il verso o l'aspetto del testo.
    Private Shared Function OneLine(ByVal value As String) As String
        Dim builder As New StringBuilder()
        For Each c As Char In If(value, String.Empty)
            Dim category As UnicodeCategory = Char.GetUnicodeCategory(c)
            If category = UnicodeCategory.Format Then Continue For
            If Char.IsControl(c) OrElse Char.IsWhiteSpace(c) Then
                If builder.Length > 0 AndAlso builder(builder.Length - 1) <> " "c Then builder.Append(" "c)
            Else
                builder.Append(c)
            End If
        Next
        Dim text As String = builder.ToString().Trim()
        Return If(text.Length > MaxText, text.Substring(0, MaxText) & "...", text)
    End Function

    Private Shared Function Record(ByVal outcome As String, ByVal detail As String) As Boolean
        Try
            KeepStoreLog.Info("avviso-iscrizione", "result=" & outcome & If(String.IsNullOrEmpty(detail), String.Empty, " detail=" & detail), Nothing)
        Catch
        End Try
        Return False
    End Function
End Class

' Tetto per azienda contro le iscrizioni automatiche, in memoria: oltre, il negozio riceve la copia nascosta di sempre.
Friend NotInheritable Class KeepStoreSignupNoticeLimiter
    Private Const MaxPerCompanyHour As Integer = 30
    Private ReadOnly _sync As New Object()
    Private ReadOnly _sent As New Dictionary(Of Integer, Queue(Of DateTime))()

    Friend Function TryReserve(ByVal companyId As Integer, ByVal nowUtc As DateTime) As Boolean
        SyncLock _sync
            Dim times As Queue(Of DateTime) = Nothing
            If Not _sent.TryGetValue(companyId, times) Then
                times = New Queue(Of DateTime)()
                _sent(companyId) = times
            End If
            While times.Count > 0 AndAlso times.Peek() <= nowUtc.AddHours(-1)
                times.Dequeue()
            End While
            If times.Count >= MaxPerCompanyHour Then Return False
            times.Enqueue(nowUtc)
            Return True
        End SyncLock
    End Function
End Class
