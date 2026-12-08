Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Reflection
Imports System.Web
Imports System.Web.Util

' COOKIE-VALIDATION-SITE-1A. Un solo cookie con un valore che la convalida di ASP.NET rifiuta (per esempio `<script>` o `&#`, anche scritto da
' un altro sito sullo stesso dominio) mandava a InternalError.htm ogni pagina con sessione: in modalita di convalida 4.0 la prima lettura di
' Request.Cookies (il modulo della sessione, SessionIDManager.GetSessionID) convalida TUTTA la raccolta. Il visitatore non poteva farci niente.
' Qui, all'inizio di ogni richiesta, si tolgono dalla raccolta vera dei cookie (HttpRequest.EnsureCookies, la stessa che Request.Cookies
' convalida dopo; Request.Unvalidated.Cookies e solo una copia) i cookie che la regola del framework rifiuterebbe: quei cookie per il sito non
' esistono, gli altri restano. Riscrivere l'intestazione Cookie non basta: la raccolta si costruisce dal valore originale del worker request.
' Limiti: Response.Cookies.Set/Remove ricostruisce la raccolta dall'intestazione grezza (Request.ResetCookies), quindi in quella sola richiesta
' il cookie rifiutato ricompare, senza errore; due cookie con lo stesso nome se ne vanno tutti e due. Se un passo fallisce la richiesta resta com'era.
Public NotInheritable Class KeepStoreRequestCookieFilter

    Private Shared ReadOnly EnsureCookiesMethod As MethodInfo = FindEnsureCookies()

    Private Sub New()
    End Sub

    Private Shared Function FindEnsureCookies() As MethodInfo
        Try
            Return GetType(HttpRequest).GetMethod("EnsureCookies", BindingFlags.Instance Or BindingFlags.NonPublic, Nothing, Type.EmptyTypes, Nothing)
        Catch
            Return Nothing
        End Try
    End Function

    ' Numero di cookie tolti (0 se nessuno), -1 se il filtro non ha potuto agire (richiesta invariata). Nessun nome o valore nel registro.
    Public Shared Function RemoveRejectedCookies(ByVal context As HttpContext) As Integer
        Try
            If context Is Nothing OrElse context.Request Is Nothing OrElse EnsureCookiesMethod Is Nothing Then Return -1
            If String.IsNullOrEmpty(context.Request.Headers("Cookie")) Then Return 0
            Dim cookies As HttpCookieCollection = TryCast(EnsureCookiesMethod.Invoke(context.Request, Nothing), HttpCookieCollection)
            If cookies Is Nothing Then Return -1
            Dim rejected As New List(Of String)
            For i As Integer = 0 To cookies.Count - 1
                Dim cookie As HttpCookie = cookies(i)
                If cookie Is Nothing Then Continue For
                If IsRejected(context, cookie.Name, cookie.Value) Then rejected.Add(If(cookie.Name, String.Empty))
            Next
            For Each name As String In rejected
                cookies.Remove(name)
            Next
            Return rejected.Count
        Catch
            Return -1
        End Try
    End Function

    ' Stessa regola di HttpRequest.ValidateString per i cookie: valori vuoti mai rifiutati, caratteri NUL tolti prima del validatore attivo.
    Friend Shared Function IsRejected(ByVal context As HttpContext, ByVal name As String, ByVal value As String) As Boolean
        If String.IsNullOrEmpty(value) Then Return False
        Dim cleaned As String = value.Replace(ChrW(0), String.Empty)
        Dim index As Integer
        Return Not RequestValidator.Current.InvokeIsValidRequestString(context, cleaned, RequestValidationSource.Cookies, name, index)
    End Function

End Class
