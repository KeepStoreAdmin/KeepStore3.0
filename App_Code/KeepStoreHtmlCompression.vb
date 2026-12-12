Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.IO.Compression
Imports System.Web
Imports System.Web.UI

' SERVER-COMPRESSION-1B. Compressione gzip dell'HTML deciso nel codice, a pagina finita (Global.asax, PostRequestHandlerExecute),
' perche IIS non sa distinguere il visitatore anonimo dall'utente collegato. Si comprime SOLO l'HTML di una pagina WebForms anonima:
' l'HTML dell'utente collegato contiene dati personali stabili accanto a input riflesso (ReturnUrl), cioe l'oracolo dell'attacco BREACH.
' Il gettone anti-falsificazione e mascherato a ogni emissione (CatalogAsyncCartSupport) e il ViewState e cifrato
' (ApplyViewStateEncryption, PreRequestHandlerExecute), cosi la pagina anonima non porta segreti costanti per sessione.
' Redirect, Response.End ed errori non passano da PostRequestHandlerExecute: restano non compressi. Interruttore:
' appSettings KeepStore.HtmlCompression.Enabled = "false" spegne (assente = acceso).
Public NotInheritable Class KeepStoreHtmlCompression

    Public Shared ReadOnly AuthenticationKeys As String() = {
        "LoginId", "LoginID", "LoginEmail", "LoginNomeCognome", "Login_User", "UtentiId", "UtentiID", "AuthenticatedAziendaID"
    }

    Private Sub New()
    End Sub

    Public Shared Function IsEnabled() As Boolean
        Try
            Dim v As String = ConfigurationManager.AppSettings("KeepStore.HtmlCompression.Enabled")
            Return Not String.Equals(If(v, String.Empty).Trim(), "false", StringComparison.OrdinalIgnoreCase)
        Catch
            Return False
        End Try
    End Function

    ' True if the client accepts gzip: a "gzip" (or "*") coding without q=0.
    Public Shared Function AcceptsGzip(ByVal acceptEncoding As String) As Boolean
        If String.IsNullOrEmpty(acceptEncoding) Then Return False
        Dim star As Boolean = False
        For Each part As String In acceptEncoding.Split(","c)
            Dim pieces As String() = part.Split(";"c)
            Dim coding As String = pieces(0).Trim()
            Dim zero As Boolean = False
            For index As Integer = 1 To pieces.Length - 1
                Dim p As String = pieces(index).Trim().Replace(" ", "")
                If p.StartsWith("q=", StringComparison.OrdinalIgnoreCase) Then
                    Dim q As Double
                    If Not Double.TryParse(p.Substring(2), Global.System.Globalization.NumberStyles.Float, Global.System.Globalization.CultureInfo.InvariantCulture, q) OrElse q <= 0 Then zero = True
                End If
            Next
            If String.Equals(coding, "gzip", StringComparison.OrdinalIgnoreCase) Then Return Not zero
            If coding = "*" Then star = Not zero
        Next
        Return star
    End Function

    ' Pure decision, tested by Tools/Test-HtmlCompressionDecision.ps1.
    Public Shared Function ShouldCompress(ByVal enabled As Boolean, ByVal isPage As Boolean, ByVal httpMethod As String, ByVal statusCode As Integer,
                                          ByVal contentType As String, ByVal buffered As Boolean, ByVal headersWritten As Boolean,
                                          ByVal hasContentEncoding As Boolean, ByVal acceptEncoding As String, ByVal authenticated As Boolean,
                                          ByVal viewStateEncrypted As Boolean) As Boolean
        If Not enabled OrElse Not isPage Then Return False
        If Not String.Equals(httpMethod, "GET", StringComparison.Ordinal) Then Return False
        If statusCode <> 200 Then Return False
        If contentType Is Nothing OrElse Not contentType.Trim().StartsWith("text/html", StringComparison.OrdinalIgnoreCase) Then Return False
        If Not buffered OrElse headersWritten OrElse hasContentEncoding Then Return False
        If authenticated OrElse Not viewStateEncrypted Then Return False
        Return AcceptsGzip(acceptEncoding)
    End Function

    Public Shared Function IsAuthenticated(ByVal context As HttpContext) As Boolean
        If context Is Nothing OrElse context.Session Is Nothing Then Return False
        For Each key As String In AuthenticationKeys
            If IsAuthenticationValue(key, context.Session(key)) Then Return True
        Next
        Return False
    End Function

    ' Identifier keys: anonymous visitors carry -1, 0 or empty (Page.master sets LoginId = -1); any other value, even unreadable,
    ' counts as signed in (fail closed: the page is not compressed). Text keys: any non-blank value counts as signed in.
    Public Shared Function IsAuthenticationValue(ByVal key As String, ByVal value As Object) As Boolean
        If value Is Nothing OrElse TypeOf value Is DBNull Then Return False
        Dim text As String = Convert.ToString(value, Global.System.Globalization.CultureInfo.InvariantCulture).Trim()
        If text.Length = 0 Then Return False
        If key.EndsWith("Id", StringComparison.OrdinalIgnoreCase) OrElse key.EndsWith("ID", StringComparison.Ordinal) Then
            Dim n As Long
            If Long.TryParse(text, Global.System.Globalization.NumberStyles.Integer, Global.System.Globalization.CultureInfo.InvariantCulture, n) Then Return n > 0
        End If
        Return True
    End Function

    ' PreRequestHandlerExecute: before PreInit, every WebForms page encrypts its ViewState.
    Public Shared Sub ApplyViewStateEncryption(ByVal context As HttpContext)
        Try
            Dim page As Page = TryCast(If(context Is Nothing, Nothing, context.Handler), Page)
            If page IsNot Nothing Then page.ViewStateEncryptionMode = ViewStateEncryptionMode.Always
        Catch
        End Try
    End Sub

    ' PostRequestHandlerExecute: the page has rendered into the buffer; gzip it if the decision allows.
    Public Shared Sub Apply(ByVal context As HttpContext)
        Try
            If context Is Nothing OrElse context.Request Is Nothing OrElse context.Response Is Nothing Then Return
            Dim page As Page = TryCast(context.Handler, Page)
            Dim response As HttpResponse = context.Response
            Dim ok As Boolean = ShouldCompress(IsEnabled(), page IsNot Nothing, context.Request.HttpMethod, response.StatusCode,
                                               response.ContentType, response.BufferOutput, response.HeadersWritten,
                                               response.Headers("Content-Encoding") IsNot Nothing, context.Request.Headers("Accept-Encoding"),
                                               IsAuthenticated(context),
                                               page IsNot Nothing AndAlso page.ViewStateEncryptionMode = ViewStateEncryptionMode.Always)
            If Not ok Then Return
            response.Filter = New GZipStream(response.Filter, CompressionMode.Compress)
            response.AppendHeader("Content-Encoding", "gzip")
            response.AppendHeader("Vary", "Accept-Encoding")
        Catch
        End Try
    End Sub
End Class
