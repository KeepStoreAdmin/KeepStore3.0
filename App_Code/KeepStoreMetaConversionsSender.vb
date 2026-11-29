Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Globalization
Imports System.Web

' META-CAPI-1B. Aggancio della Conversions API al sito: chiamato dal master DOPO il Purchase del browser (snippet assegnato e marcatore consumato), fuori dal suo Try.
' Prepara nella richiesta un evento immutabile (stesso event_id del browser) e lo mette in coda; l'invio a Meta avviene fuori dalla richiesta. Non lancia MAI eccezioni:
' un problema della Conversions API non tocca il pixel del browser ne la pagina. Condizioni: interruttore acceso, consenso m accettato (e, se impostata, scelta dalla data
' minima in poi), azienda dell'host uguale a quella del documento, pagina della ricevuta o del dettaglio, una sola volta per richiesta.
Public NotInheritable Class KeepStoreMetaConversionsSender
    Private Sub New()
    End Sub

    Public Const SentItemKey As String = "KeepStore:MetaCapi:Sent"
    Public Const LogArea As String = "meta-capi"
    Private Shared _queue As IKeepStoreBackgroundQueue = New HostingBackgroundQueue()

    Friend Shared Property Queue As IKeepStoreBackgroundQueue
        Get
            Return _queue
        End Get
        Set(ByVal value As IKeepStoreBackgroundQueue)
            _queue = value
        End Set
    End Property

    Public Shared Sub TrySendPurchase(ByVal context As HttpContext, ByVal pageVirtualPath As String, ByVal pixelId As String, ByVal purchase As KeepStoreMetaPixel.PurchaseData)
        Try
            If context Is Nothing OrElse context.Request Is Nothing OrElse purchase Is Nothing OrElse String.IsNullOrEmpty(pixelId) Then Return
            If Not KeepStoreMetaConversions.IsEnabled() Then Return
            If context.Items(SentItemKey) IsNot Nothing Then Return
            If Not KeepStoreMetaPixel.IsPurchasePage(pageVirtualPath) Then Return
            Dim request As HttpRequest = context.Request
            If KeepStoreConsent.ReadState(request, KeepStoreConsent.ScopeMeta) <> KeepStoreConsent.ConsentState.Accepted Then Return
            Dim since As Long = KeepStoreMetaConversions.ParseConsentSince(Convert.ToString(ConfigurationManager.AppSettings(KeepStoreMetaConversions.ConsentSinceSettingName), CultureInfo.InvariantCulture))
            Dim consentCookie As HttpCookie = request.Cookies(KeepStoreConsent.CookieName)
            Dim consentEpoch As Long = KeepStoreConsent.ParseEpoch(If(consentCookie Is Nothing, Nothing, consentCookie.Value))
            If Not KeepStoreMetaConversions.IsConsentRecentEnough(consentEpoch, since) Then Return

            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
            If tenant Is Nothing OrElse tenant.CompanyId <= 0 OrElse tenant.CompanyId <> purchase.CompanyId Then Return

            Dim sourceUrl As String = StorefrontSeoTenantContext.BuildCanonicalUrl(context, pageVirtualPath.Substring(1))
            Dim userAgent As String = KeepStoreMetaConversions.CleanUserAgent(request.UserAgent)
            Dim clientIp As String = KeepStoreMetaConversions.PublicClientIp(request.UserHostAddress)
            Dim fbp As String = KeepStoreMetaConversions.CleanFbp(CookieValue(request, "_fbp"))
            Dim fbc As String = KeepStoreMetaConversions.CleanFbc(CookieValue(request, "_fbc"))
            Dim eventTime As Long = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
            Dim json As String = KeepStoreMetaConversions.BuildEventJson(purchase.DocumentId, purchase.Total, purchase.ArticleIds, eventTime, sourceUrl, clientIp, userAgent, fbp, fbc)
            If json.Length = 0 Then
                WriteOutcome("PAYLOAD_SKIPPED", purchase.DocumentId, purchase.CompanyId)
                Return
            End If

            Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings(KeepStoreMetaConversionsCredential.ConnectionStringName)
            Dim identity As String = New EmailDatabaseIdentityProvider().GetIdentity(If(settings Is Nothing, Nothing, settings.ConnectionString))
            If String.IsNullOrEmpty(identity) Then
                WriteOutcome("IDENTITY_MISSING", purchase.DocumentId, purchase.CompanyId)
                Return
            End If

            Dim job As New MetaCapiJob(identity, purchase.CompanyId, pixelId, purchase.DocumentId, json)
            Dim root As String = KeepStoreMetaConversionsCredential.DefaultRoot
            Dim webRoot As String = HttpRuntime.AppDomainAppPath
            context.Items(SentItemKey) = True
            _queue.Enqueue(Sub() RunJob(job, root, webRoot))
        Catch
            Try
                If purchase IsNot Nothing Then WriteOutcome("PREPARE_FAILED", purchase.DocumentId, purchase.CompanyId)
            Catch
            End Try
        End Try
    End Sub

    Friend Shared Sub RunJob(ByVal job As MetaCapiJob, ByVal root As String, ByVal webRoot As String)
        Try
            Dim outcome As String = KeepStoreMetaConversions.Dispatch(job, root, webRoot, New HttpMetaTransport())
            WriteOutcome(outcome, job.DocumentId, job.CompanyId)
        Catch
        End Try
    End Sub

    ' Solo codici e numeri: mai token, IP, user agent, cookie o corpo della risposta.
    Private Shared Sub WriteOutcome(ByVal outcome As String, ByVal documentId As Integer, ByVal companyId As Integer)
        Try
            KeepStoreLog.Info(LogArea, "Purchase " & outcome & " documento=" & documentId.ToString(CultureInfo.InvariantCulture) & " azienda=" & companyId.ToString(CultureInfo.InvariantCulture))
        Catch
        End Try
    End Sub

    Private Shared Function CookieValue(ByVal request As HttpRequest, ByVal name As String) As String
        Dim cookie As HttpCookie = request.Cookies(name)
        If cookie Is Nothing Then Return String.Empty
        Return cookie.Value
    End Function
End Class
