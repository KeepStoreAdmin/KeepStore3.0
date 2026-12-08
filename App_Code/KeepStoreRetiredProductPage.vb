Option Strict On
Option Explicit On

Imports System
Imports System.Globalization
Imports System.Web

' PRINT-PAGE-RETIRE-1A. Ponte della vecchia versione stampabile della scheda (decisione del PO 08/12/2026: ritirarla; la scheda prodotto si stampa con il
' suo pulsante). vers_stampabile.aspx e art_stampabile.aspx sono una sola direttiva:
' `<%@ Page Language="VB" AutoEventWireup="false" EnableSessionState="false" Inherits="KeepStoreRetiredProductPage" %>`, senza code-behind.
' Si sovrascrive ProcessRequest e NON si chiama MyBase (nessun ciclo di pagina, ViewState, master). Si legge soltanto l'id della query, senza la
' validazione della richiesta (un altro parametro con "<" non deve portare alla pagina di errore): un solo valore, solo cifre, intero positivo.
' GET/HEAD 301, altri metodi 303 verso <cartella dell'applicazione>/articolo.aspx?id=N; TCid e altri parametri non passano (la vecchia pagina non li usava).
' Id mancante, doppio o non valido: lo stesso 410 delle pagine ritirate. Nessuna sessione, database, cookie o eco della richiesta.
' Prova: Tools\Test-PrintPageRetired.ps1.
Public Class KeepStoreRetiredProductPage
    Inherits System.Web.UI.Page

    Public Const ProductPage As String = "articolo.aspx"

    Public Overrides Sub ProcessRequest(ByVal context As HttpContext)
        Dim target As String = BuildTarget(context.Request.Unvalidated.QueryString.GetValues("id"), context.Request.ApplicationPath)
        WriteResponse(context, target)
    End Sub

    ' Destinazione relativa alla cartella dell'applicazione, oppure Nothing se l'id non e valido.
    Public Shared Function BuildTarget(ByVal ids() As String, ByVal applicationPath As String) As String
        If ids Is Nothing OrElse ids.Length <> 1 Then Return Nothing
        Dim raw As String = ids(0)
        If String.IsNullOrEmpty(raw) Then Return Nothing
        ' NumberStyles.None: solo cifre ASCII, niente segno, spazi, decimali o esponente.
        Dim id As Integer
        If Not Integer.TryParse(raw, NumberStyles.None, CultureInfo.InvariantCulture, id) OrElse id <= 0 Then Return Nothing
        Return ProductPagePath(applicationPath) & "?id=" & id.ToString(CultureInfo.InvariantCulture)
    End Function

    Public Shared Function StatusFor(ByVal method As String) As Integer
        Dim permanent As Boolean =
            String.Equals(method, "GET", StringComparison.OrdinalIgnoreCase) OrElse
            String.Equals(method, "HEAD", StringComparison.OrdinalIgnoreCase)
        Return If(permanent, 301, 303)
    End Function

    ' Mai "//articolo.aspx" (sarebbe letto come un altro host): stessa regola di LegacyPromotionRoutePolicy.
    Private Shared Function ProductPagePath(ByVal applicationPath As String) As String
        Dim root As String = Convert.ToString(applicationPath)
        If String.IsNullOrWhiteSpace(root) OrElse root = "/" Then Return "/" & ProductPage
        Return "/" & root.Trim("/"c) & "/" & ProductPage
    End Function

    Private Shared Sub WriteResponse(ByVal context As HttpContext, ByVal target As String)
        If target Is Nothing Then
            KeepStoreRetiredPage.WriteGone(context)
            Return
        End If
        Dim r As HttpResponse = context.Response
        r.Clear()
        r.StatusCode = StatusFor(context.Request.HttpMethod)
        r.RedirectLocation = target
        r.TrySkipIisCustomErrors = True
        r.SuppressContent = True
    End Sub
End Class
