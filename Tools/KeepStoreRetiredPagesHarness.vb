Option Strict On
Option Explicit On

Imports System
Imports System.IO
Imports System.Web

' LEGACY-PAGES-CLEANUP-1A. Prova unitaria del ponte delle pagine ritirate (App_Code\KeepStoreRetiredPage.vb, compilato con questo file da
' Tools\Test-KeepStoreRetiredPages.ps1) con un HttpContext finto: 410, testo fisso, nessun redirect, nessuna eco della richiesta, text/plain.
Public Module KeepStoreRetiredPagesHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Run(ByVal handler As IHttpHandler, ByVal url As String, ByVal query As String, ByRef body As String) As HttpResponse
        Dim writer As New StringWriter()
        Dim response As New HttpResponse(writer)
        Dim request As New HttpRequest("pagina.aspx", url, query)
        Dim context As New HttpContext(request, response)
        handler.ProcessRequest(context)
        response.Flush()
        body = writer.ToString()
        Return response
    End Function

    Public Function Main() As Integer
        Dim body As String = Nothing
        Dim r As HttpResponse = Run(New KeepStoreRetiredPage(), "https://shop.example.test/lastminute.aspx?x=<script>&n=1", "x=<script>&n=1", body)
        Check(r.StatusCode = 410 AndAlso r.StatusDescription = "Gone", "pagina: stato 410 Gone")
        Check(body = KeepStoreRetiredPage.GoneText, "pagina: testo fisso, nessuna eco dei parametri")
        Check(String.IsNullOrEmpty(r.RedirectLocation) AndAlso Not r.IsRequestBeingRedirected, "pagina: nessun redirect")
        Check(r.ContentType = "text/plain" AndAlso r.Charset = "utf-8", "pagina: text/plain utf-8")
        Dim body2 As String = Nothing
        Dim h As HttpResponse = Run(New KeepStoreRetiredHandler(), "https://shop.example.test/codebar.ashx?code=123", "code=123", body2)
        Check(h.StatusCode = 410 AndAlso body2 = KeepStoreRetiredPage.GoneText AndAlso String.IsNullOrEmpty(h.RedirectLocation), "gestore .ashx: stesso 410 e stesso testo")
        Check(New KeepStoreRetiredHandler().IsReusable, "gestore .ashx: senza stato, riusabile")
        Console.WriteLine("RETIRED_PAGES_UNIT failures=" & failures.ToString())
        Return If(failures = 0, 0, 1)
    End Function
End Module
