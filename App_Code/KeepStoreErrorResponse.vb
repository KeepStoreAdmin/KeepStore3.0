Imports System.IO
Imports System.Text
Imports System.Web

' SITE-ERROR-STATUS-1A: una pagina o un gestore ASP.NET inesistente (HttpException 404) risponde 404 con la pagina
' FileNotFound.htm. Prima customErrors con redirectMode ResponseRewrite restituiva la stessa pagina con stato 200
' (soft 404 per i motori di ricerca), o con ResponseRedirect un 302 verso la pagina.
' Solo i 404: per gli altri errori Server.ClearError toglierebbe l'evento del registro di Windows, unica traccia in produzione,
' quindi restano a customErrors. Nessun dettaglio dell'eccezione nella risposta.
Public NotInheritable Class KeepStoreErrorResponse
    Private Const NotFoundPage As String = "~/FileNotFound.htm"
    Private Const FallbackBody As String = "<!doctype html><html lang=""it""><head><meta charset=""utf-8""><meta name=""robots"" content=""noindex,nofollow""><title>Pagina non trovata</title></head><body><h1>Pagina non trovata (404)</h1><p><a href=""/Default.aspx"">Torna alla home</a></p></body></html>"

    Private Sub New()
    End Sub

    Public Shared Function IsMissingResource(ByVal ex As Exception) As Boolean
        Dim httpError As HttpException = TryCast(ex, HttpException)
        Return httpError IsNot Nothing AndAlso httpError.GetHttpCode() = 404
    End Function

    ' Vero se ha scritto la risposta 404 (e tolto l'errore); falso se l'errore resta a customErrors.
    Public Shared Function TryWrite(ByVal context As HttpContext, ByVal ex As Exception) As Boolean
        If context Is Nothing OrElse context.Response Is Nothing OrElse context.Server Is Nothing Then Return False
        If Not context.IsCustomErrorEnabled Then Return False
        If Not IsMissingResource(ex) Then Return False
        Dim response As HttpResponse = context.Response
        ' Intestazioni gia inviate (BufferOutput falso, Flush): lo stato non si puo piu cambiare.
        If response.HeadersWritten Then Return False

        Dim body As String = FallbackBody
        Try
            Dim path As String = context.Server.MapPath(NotFoundPage)
            If File.Exists(path) Then body = File.ReadAllText(path, Encoding.UTF8)
        Catch
            body = FallbackBody
        End Try

        context.Server.ClearError()
        response.Clear()
        response.RedirectLocation = Nothing
        response.StatusCode = 404
        response.StatusDescription = "Not Found"
        response.TrySkipIisCustomErrors = True
        response.SuppressFormsAuthenticationRedirect = True
        response.ContentType = "text/html"
        response.ContentEncoding = Encoding.UTF8
        If Not String.Equals(context.Request.HttpMethod, "HEAD", StringComparison.OrdinalIgnoreCase) Then
            response.Write(body)
        End If
        context.ApplicationInstance.CompleteRequest()
        Return True
    End Function
End Class
