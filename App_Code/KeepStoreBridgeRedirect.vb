Option Strict On
Option Explicit On

Imports System
Imports System.Web

' QUERY-VALIDATION-OTHER-PAGES-1A. Rinvio di un ponte di compatibilita senza il ciclo della pagina WebForms. In modo 4.0 la convalida della
' richiesta scatta quando il ciclo legge la query o il modulo (prima di PreInit): una query o un corpo con "<script>" portavano alla pagina di
' errore invece del rinvio. I ponti sostituiscono ProcessRequest, NON chiamano MyBase e non leggono nulla della richiesta oltre al metodo e alla
' cartella dell'applicazione: nessuna sessione, cookie, database, master o eco della richiesta. Destinazione relativa all'applicazione, mai "//".
' Corpo vuoto (SuppressContent), anche per HEAD. Prova: Tools\Test-QueryValidationBridges.ps1.
Public NotInheritable Class KeepStoreBridgeRedirect
    Private Sub New()
    End Sub

    ' "/pagina" alla radice, "/cartella/pagina" sotto una cartella; mai "//pagina" (sarebbe letto come un altro host).
    Public Shared Function AppPagePath(ByVal applicationPath As String, ByVal page As String) As String
        Dim root As String = Convert.ToString(applicationPath)
        If String.IsNullOrWhiteSpace(root) OrElse root = "/" Then Return "/" & page
        Return "/" & root.Trim("/"c) & "/" & page
    End Function

    ' GET e HEAD: 301 permanente; ogni altro metodo: 303, la destinazione si apre in GET.
    Public Shared Function PermanentStatusFor(ByVal method As String) As Integer
        Dim permanent As Boolean =
            String.Equals(method, "GET", StringComparison.OrdinalIgnoreCase) OrElse
            String.Equals(method, "HEAD", StringComparison.OrdinalIgnoreCase)
        Return If(permanent, 301, 303)
    End Function

    Public Shared Sub Send(ByVal context As HttpContext, ByVal status As Integer, ByVal target As String)
        Dim r As HttpResponse = context.Response
        r.Clear()
        r.StatusCode = status
        r.RedirectLocation = target
        r.TrySkipIisCustomErrors = True
        r.SuppressContent = True
    End Sub
End Class

' Ponte della vecchia maschera di ricerca avanzata (ritirata con KS-A04): la pagina e una sola direttiva con Inherits verso questa classe, senza
' code-behind. GET/HEAD 301, altri metodi 303 verso il catalogo; nessun valore della richiesta viene letto o inoltrato.
Public Class KeepStoreCatalogBridgePage
    Inherits System.Web.UI.Page

    Public Const CatalogPage As String = "articoli.aspx"

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        Dim target As String = KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, CatalogPage)
        KeepStoreBridgeRedirect.Send(context, KeepStoreBridgeRedirect.PermanentStatusFor(context.Request.HttpMethod), target)
    End Sub
End Class
