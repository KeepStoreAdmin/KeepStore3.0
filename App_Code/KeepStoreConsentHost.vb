Option Strict On
Option Explicit On

Imports System.Web

' PRIVACY-COOKIE-BANNER-1A/1B, TIKTOK-PIXEL-1A. Le finalita di terzi attive per l'azienda dell'host, con le stesse regole del master (KeepStoreConsent.ScopesFor): ID pixel valido con
' l'interruttore di Meta o di TikTok, ID Merchant con l'interruttore del widget o del sondaggio (letture dalle cache di 10 minuti). Una sola sede, usata da consent.aspx e da privacy.aspx.
' Host sconosciuto o nessuna azienda = stringa vuota. Fuori dalla parte pura (KeepStoreConsent) perche legge configurazione e dati.
Public NotInheritable Class KeepStoreConsentHost
    Private Sub New()
    End Sub

    Public Shared Function ActiveScopesForHost(ByVal context As HttpContext) As String
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant Is Nothing OrElse tenant.CompanyId <= 0 Then Return String.Empty
        Dim pixelId As String = String.Empty
        If KeepStoreMetaPixel.IsEnabled() Then pixelId = KeepStoreMetaPixelData.PixelIdForCompany(tenant.CompanyId)
        Dim merchantId As String = String.Empty
        If KeepStoreGoogleStoreWidget.IsEnabled() OrElse KeepStoreGoogleCustomerReviews.IsEnabled() Then merchantId = KeepStoreGoogleStoreWidgetData.MerchantIdForCompany(tenant.CompanyId)
        ' TIKTOK-PIXEL-1A: codice del pixel di TikTok solo con il suo interruttore acceso.
        Dim tiktokPixelId As String = String.Empty
        If KeepStoreTikTokPixel.IsEnabled() Then tiktokPixelId = KeepStoreTikTokPixelData.PixelIdForCompany(tenant.CompanyId)
        Return KeepStoreConsent.ScopesFor(pixelId, merchantId, KeepStoreGoogleStoreWidget.IsEnabled(), KeepStoreGoogleCustomerReviews.IsEnabled(), tiktokPixelId:=tiktokPixelId)
    End Function
End Class
