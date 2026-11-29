Option Strict On
Option Explicit On

Imports System
Imports System.Web

' PRIVACY-COOKIE-BANNER-1B. Informativa: titolare dai dati dell'azienda dell'host (profilo legale SOLO con lo stesso CompanyId, come Contattaci; nessun dato dalla sessione
' ne da un'altra azienda) e sezione "Cookie e strumenti simili" dal catalogo (KeepStoreCookieCatalog), con le righe di terzi solo per le finalita attive per l'host e il
' collegamento "Gestisci cookie" solo se ce ne sono (consent.aspx risponde 404 altrimenti). Testo in BOZZA: lo approva il PO prima della pubblicazione.
Partial Class privacy
    Inherits System.Web.UI.Page

    Protected Sub Page_Load(ByVal sender As Object, ByVal e As EventArgs) Handles Me.Load
        Dim companyName As String = String.Empty
        Dim legalName As String = String.Empty
        Dim vat As String = String.Empty
        Dim address As String = String.Empty
        Try
            Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(Context)
            If tenant IsNot Nothing AndAlso tenant.CompanyId > 0 Then
                companyName = If(tenant.CompanyName, String.Empty)
                Dim legal As StorefrontCompanyLegalProfile = tenant.LegalProfile
                If legal IsNot Nothing AndAlso legal.CompanyId = tenant.CompanyId Then
                    legalName = legal.LegalName
                    vat = legal.VatNumber
                    address = JoinAddress(legal.RegisteredAddress, legal.RegisteredPostalCode, legal.RegisteredCity, legal.RegisteredProvince)
                End If
            End If
        Catch
            companyName = String.Empty
            legalName = String.Empty
            vat = String.Empty
            address = String.Empty
        End Try
        Dim manageHref As String = String.Empty
        Dim scopes As String = KeepStoreConsentHost.ActiveScopesForHost(Context)
        If scopes.Length > 0 Then manageHref = KeepStoreConsent.ManageHref(ResolveUrl("~/consent.aspx"), Request.RawUrl)
        litOwner.Text = KeepStoreCookieCatalog.BuildOwnerHtml(companyName, legalName, vat, address, "Contattaci.aspx")
        litCookieCatalog.Text = KeepStoreCookieCatalog.BuildSectionHtml(scopes, manageHref)
    End Sub

    ' "Via Roma 1, 00100 Roma (RM)": solo le parti presenti.
    Private Shared Function JoinAddress(ByVal street As String, ByVal postalCode As String, ByVal city As String, ByVal province As String) As String
        Dim s As String = If(street, String.Empty).Trim()
        Dim tail As String = (If(postalCode, String.Empty).Trim() & " " & If(city, String.Empty).Trim()).Trim()
        If If(province, String.Empty).Trim().Length > 0 Then tail = (tail & " (" & province.Trim() & ")").Trim()
        If s.Length > 0 AndAlso tail.Length > 0 Then Return s & ", " & tail
        Return If(s.Length > 0, s, tail)
    End Function
End Class
