Option Strict On
Option Explicit On

Imports System
Imports System.Globalization
Imports System.Threading
Imports System.Web
Imports System.Web.Hosting
Imports MySql.Data.MySqlClient

' SITE-SIGNUP-NOTICES-1A: avviso al cliente quando cambia la password o l'e-mail del suo account. Sempre acceso.
' L'indirizzo e quello scritto nell'accesso PRIMA del cambio, letto nella stessa transazione: chi ruba un account non puo dirottare l'avviso.
' Parte dopo il commit, in coda: un errore non riguarda mai il cambio. Un riavvio del sito in quell'istante puo perdere il messaggio.

Public NotInheritable Class KeepStoreSecurityRecipient
    Public Property CompanyId As Integer
    Public Property Address As String
End Class

Public NotInheritable Class KeepStoreAccountSecurityNotice
    Public Const Classification As String = "ACCOUNT_SECURITY"
    Public Const PasswordChange As Integer = 1
    Public Const EmailChange As Integer = 2

    Private Sub New()
    End Sub

    ' Dentro la transazione del cambio, con la riga dell'accesso gia bloccata. Un errore di lettura non ferma il cambio: niente avviso.
    Public Shared Function ReadRecipient(ByVal conn As MySqlConnection, ByVal tx As MySqlTransaction, ByVal loginId As Integer) As KeepStoreSecurityRecipient
        Try
            Using cmd As New MySqlCommand("SELECT l.email, u.AziendeId FROM login l INNER JOIN utenti u ON u.Id = l.UtentiId WHERE l.id = @loginId", conn, tx)
                cmd.Parameters.Add("@loginId", MySqlDbType.Int32).Value = loginId
                Using reader As MySqlDataReader = cmd.ExecuteReader()
                    If Not reader.Read() OrElse reader.IsDBNull(0) OrElse reader.IsDBNull(1) Then Return Nothing
                    Return New KeepStoreSecurityRecipient() With {.Address = Convert.ToString(reader.GetValue(0), CultureInfo.InvariantCulture),
                                                                  .CompanyId = Convert.ToInt32(reader.GetValue(1), CultureInfo.InvariantCulture)}
                End Using
            End Using
        Catch ex As Exception
            Record("READ_FAILED", ex.GetType().Name)
            Return Nothing
        End Try
    End Function

    ' Dopo il commit. Mai un'eccezione verso la pagina.
    Public Shared Sub Send(ByVal context As HttpContext, ByVal account As KeepStoreSecurityRecipient, ByVal change As Integer)
        Try
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
            If tenant Is Nothing Then
                Record("INVALID", "TENANT")
                Return
            End If
            ' Marchio e testi si preparano adesso: nella coda la richiesta non c'e piu.
            Send(New TenantEmailDeliveryService(), AddressOf EnqueueOnHost, tenant.CompanyId, BrandOf(tenant), account, change, DateTime.Now)
        Catch ex As Exception
            Record("FAILED", ex.GetType().Name)
        End Try
    End Sub

    Friend Shared Function Send(ByVal service As ITenantEmailDeliveryService, ByVal enqueue As Action(Of Action), ByVal companyId As Integer, ByVal brand As KeepStoreEmailBrandInfo,
                                ByVal account As KeepStoreSecurityRecipient, ByVal change As Integer, ByVal localTime As DateTime) As String
        Try
            If companyId <= 0 OrElse account Is Nothing OrElse account.CompanyId <> companyId OrElse String.IsNullOrWhiteSpace(account.Address) Then Return Record("INVALID", String.Empty)
            Dim rendered As KeepStoreEmailRenderResult = Render(brand, change, localTime)
            Dim message As New TenantEmailDeliveryRequest() With {
                .AziendaId = companyId,
                .CorrelationId = "security-" & Guid.NewGuid().ToString("N"),
                .Classification = Classification,
                .Subject = If(change = EmailChange, "Indirizzo e-mail del tuo account cambiato", KeepStoreEmailSubjects.PasswordChanged(If(brand Is Nothing, String.Empty, brand.CompanyName))),
                .HtmlBody = rendered.HtmlBody,
                .PlainTextBody = rendered.PlainTextBody
            }
            message.ToRecipients.Add(New TenantEmailRecipient() With {.Address = account.Address.Trim(), .DisplayName = String.Empty})
            enqueue(Sub() Deliver(service, message))
            Return "QUEUED"
        Catch ex As Exception
            Return Record("FAILED", ex.GetType().Name)
        End Try
    End Function

    Public Shared Function BrandOf(ByVal tenant As StorefrontSeoTenantIdentity) As KeepStoreEmailBrandInfo
        Dim brand As New KeepStoreEmailBrandInfo()
        brand.CompanyName = tenant.CompanyName
        brand.SupportEmail = tenant.SupportEmail
        brand.Phone = tenant.SupportPhone
        brand.SiteUrl = tenant.CanonicalBaseUrl
        brand.LogoWeb = tenant.LogoFileName
        Return brand
    End Function

    Private Shared Function Render(ByVal brand As KeepStoreEmailBrandInfo, ByVal change As Integer, ByVal localTime As DateTime) As KeepStoreEmailRenderResult
        Dim moment As String = localTime.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture) & " alle " & localTime.ToString("HH:mm", CultureInfo.InvariantCulture)
        Dim model As New KeepStoreEmailMessageModel()
        model.Brand = If(brand, New KeepStoreEmailBrandInfo())
        model.StatusBadge = "Sicurezza"
        If change = EmailChange Then
            model.Title = "L'indirizzo e-mail " & ChrW(232) & " cambiato"
            model.Intro = "L'indirizzo e-mail del tuo account " & ChrW(232) & " stato cambiato il " & moment & ". D'ora in poi scriveremo al nuovo indirizzo."
        Else
            model.Title = "La password " & ChrW(232) & " cambiata"
            model.Intro = "La password del tuo account " & ChrW(232) & " stata cambiata il " & moment & "."
        End If
        model.Preheader = "Se sei stato tu non devi fare nulla."
        model.BodyLines.Add("Se sei stato tu non devi fare nulla.")
        model.BodyLines.Add("Non sei stato tu? Contattaci subito: possiamo bloccare l'accesso al tuo account.")
        model.FooterNote = "Avviso automatico di sicurezza. Non ti chiederemo mai la password per e-mail."
        Return KeepStoreEmailRenderer.Render(model)
    End Function

    Private Shared Sub Deliver(ByVal service As ITenantEmailDeliveryService, ByVal message As TenantEmailDeliveryRequest)
        Try
            Dim result As EmailDeliveryResult = service.Deliver(message)
            If result Is Nothing OrElse result.Status <> EmailTransportOperationStatus.Succeeded Then Record("FAILED", If(result Is Nothing, "NULL", result.Code))
        Catch ex As Exception
            Record("FAILED", ex.GetType().Name)
        End Try
    End Sub

    Private Shared Sub EnqueueOnHost(ByVal work As Action)
        HostingEnvironment.QueueBackgroundWorkItem(Sub(token As CancellationToken) work())
    End Sub

    Private Shared Function Record(ByVal outcome As String, ByVal detail As String) As String
        Try
            KeepStoreLog.Info("avviso-sicurezza", "result=" & outcome & If(String.IsNullOrEmpty(detail), String.Empty, " detail=" & detail), Nothing)
        Catch
        End Try
        Return outcome
    End Function
End Class
