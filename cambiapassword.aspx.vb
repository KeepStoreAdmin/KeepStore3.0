Option Strict On
Option Explicit On

Imports System
Imports System.Web

' QUERY-VALIDATION-OTHER-PAGES-1A. Vecchio indirizzo del cambio password: 302 sempre verso <applicazione>/password.aspx, senza query.
' ProcessRequest senza MyBase (nessun ciclo di pagina): una query o un corpo con "<script>" non portano piu alla pagina di errore della convalida.
' La sessione NON si legge qui: password.aspx ha il master, che controlla l'accesso e ripristina il dispositivo ricordato; un anonimo va poi ad
' accessonegato.aspx. Prova: Tools\Test-QueryValidationBridges.ps1.
Partial Class cambiapassword
    Inherits System.Web.UI.Page

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        KeepStoreBridgeRedirect.Send(context, 302, KeepStoreBridgeRedirect.AppPagePath(context.Request.ApplicationPath, "password.aspx"))
    End Sub
End Class
