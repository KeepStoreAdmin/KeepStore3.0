Option Strict On
Option Explicit On

' SITEMAP-INCOMPLETE-CACHE-1A: ospite ASP.NET per Tools/Test-SitemapCache.ps1. Esegue una richiesta nel processo, senza IIS e senza rete.
Imports System
Imports System.Collections.Generic
Imports System.IO
Imports System.Web
Imports System.Web.Hosting

Public Class SitemapTestHost
    Inherits MarshalByRefObject

    Public Overrides Function InitializeLifetimeService() As Object
        Return Nothing
    End Function

    ' Risposta: stato, intestazioni (una per riga), riga vuota, corpo.
    Public Function Fetch(ByVal verb As String, ByVal page As String, ByVal query As String) As String
        Dim output As New StringWriter()
        Dim request As New SitemapWorkerRequest(verb, page, query, output)
        HttpRuntime.ProcessRequest(request)
        request.Done.WaitOne(60000)
        Return request.Status.ToString() & vbLf & String.Join(vbLf, request.ResponseHeaders.ToArray()) & vbLf & vbLf & output.ToString()
    End Function
End Class

Public Class SitemapWorkerRequest
    Inherits SimpleWorkerRequest

    Public Status As Integer
    Public ReadOnly ResponseHeaders As New List(Of String)()
    Public ReadOnly Done As New Threading.ManualResetEvent(False)
    Private ReadOnly _verb As String

    Public Sub New(ByVal verb As String, ByVal page As String, ByVal query As String, ByVal output As TextWriter)
        MyBase.New(page, query, output)
        _verb = verb
    End Sub

    Public Overrides Function GetHttpVerbName() As String
        Return _verb
    End Function

    Public Overrides Function GetKnownRequestHeader(ByVal index As Integer) As String
        If index = HttpWorkerRequest.HeaderHost Then Return "shop-alpha.example"
        Return MyBase.GetKnownRequestHeader(index)
    End Function

    Public Overrides Sub SendStatus(ByVal statusCode As Integer, ByVal statusDescription As String)
        Status = statusCode
    End Sub

    Public Overrides Sub SendKnownResponseHeader(ByVal index As Integer, ByVal value As String)
        ResponseHeaders.Add(HttpWorkerRequest.GetKnownResponseHeaderName(index) & ": " & value)
    End Sub

    Public Overrides Sub SendUnknownResponseHeader(ByVal name As String, ByVal value As String)
        ResponseHeaders.Add(name & ": " & value)
    End Sub

    Public Overrides Sub EndOfRequest()
        MyBase.EndOfRequest()
        Done.Set()
    End Sub
End Class
