Option Strict On
Option Explicit On

Imports System
Imports System.IO
Imports System.Web

' PRINT-PAGE-RETIRE-1A. Prova unitaria del ponte della versione stampabile (App_Code\KeepStoreRetiredProductPage.vb, compilato con
' App_Code\KeepStoreRetiredPage.vb e con questo file da Tools\Test-PrintPageRetired.ps1). Funzioni pure per id, cartella e metodo; gestore
' con un HttpContext finto (metodo GET fisso). Ultima riga: PRINT_PAGE_UNIT failures=N.
Public Module KeepStoreRetiredProductPageHarness
    Private failures As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        If ok Then
            Console.WriteLine("ok " & name)
        Else
            failures += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Run(ByVal url As String, ByVal query As String, ByRef body As String) As HttpResponse
        Dim writer As New StringWriter()
        Dim response As New HttpResponse(writer)
        Dim request As New HttpRequest("vers_stampabile.aspx", url, query)
        Dim context As New HttpContext(request, response)
        Dim page As New KeepStoreRetiredProductPage()
        page.ProcessRequest(context)
        response.Flush()
        body = writer.ToString()
        Return response
    End Function

    Private Function Target(ByVal ids() As String, ByVal appPath As String) As String
        Return KeepStoreRetiredProductPage.BuildTarget(ids, appPath)
    End Function

    Public Function Main() As Integer
        Try
            Check(Target(New String() {"20063"}, "/") = "/articolo.aspx?id=20063", "id valido alla radice")
            Check(Target(New String() {"20063"}, Nothing) = "/articolo.aspx?id=20063", "id valido, cartella sconosciuta")
            Check(Target(New String() {"20063"}, "") = "/articolo.aspx?id=20063", "id valido, cartella vuota")
            Check(Target(New String() {"7"}, "/shop") = "/shop/articolo.aspx?id=7", "id valido in /shop")
            Check(Target(New String() {"7"}, "/shop/") = "/shop/articolo.aspx?id=7", "id valido in /shop/")
            Check(Target(New String() {"2147483647"}, "/") = "/articolo.aspx?id=2147483647", "id massimo")
            Check(Target(New String() {"007"}, "/") = "/articolo.aspx?id=7", "zeri iniziali normalizzati")
            For Each bad As String In New String() {"", "0", "00", "-1", "+12", "1e3", "12abc", " 12", "12 ", "1.0", "0x1F", "2147483648", "99999999999999999999", ChrW(&HFF11) & "2", "1%2"}
                Check(Target(New String() {bad}, "/") Is Nothing, "id non valido [" & bad.Replace(ChrW(&HFF11), "U+FF11") & "] -> Nothing")
            Next
            Check(Target(Nothing, "/") Is Nothing, "nessun id -> Nothing")
            Check(Target(New String() {}, "/") Is Nothing, "elenco vuoto -> Nothing")
            Check(Target(New String() {"5", "5"}, "/") Is Nothing, "id doppio uguale -> Nothing")
            Check(Target(New String() {"5", "6"}, "/") Is Nothing, "id doppio diverso -> Nothing")
            Check(Target(New String() {Nothing}, "/") Is Nothing, "id Nothing -> Nothing")

            Check(KeepStoreRetiredProductPage.StatusFor("GET") = 301, "GET 301")
            Check(KeepStoreRetiredProductPage.StatusFor("HEAD") = 301, "HEAD 301")
            Check(KeepStoreRetiredProductPage.StatusFor("POST") = 303, "POST 303")
            Check(KeepStoreRetiredProductPage.StatusFor("PUT") = 303, "PUT 303")
            Check(KeepStoreRetiredProductPage.StatusFor(Nothing) = 303, "metodo sconosciuto 303")

            Dim body As String = Nothing
            Dim r As HttpResponse = Run("https://shop.example.test/vers_stampabile.aspx?id=20063&x=<script>&TCid=5", "id=20063&x=<script>&TCid=5", body)
            Check(r.StatusCode = 301, "gestore: 301 anche con un parametro <script> (lettura non validata)")
            Check(r.RedirectLocation = "/articolo.aspx?id=20063", "gestore: Location /articolo.aspx?id=20063 senza TCid (visto " & Convert.ToString(r.RedirectLocation) & ")")
            Check(body = "", "gestore: corpo vuoto")

            Dim body2 As String = Nothing
            Dim g As HttpResponse = Run("https://shop.example.test/vers_stampabile.aspx?x=1", "x=1", body2)
            Check(g.StatusCode = 410 AndAlso body2 = KeepStoreRetiredPage.GoneText, "gestore: senza id 410 con il testo fisso")
            Check(String.IsNullOrEmpty(g.RedirectLocation), "gestore: senza id nessun redirect")

            Dim body3 As String = Nothing
            Dim d As HttpResponse = Run("https://shop.example.test/vers_stampabile.aspx?id=5&id=5", "id=5&id=5", body3)
            Check(d.StatusCode = 410, "gestore: id doppio 410")
        Catch ex As Exception
            failures += 1
            Console.WriteLine("FAIL eccezione " & ex.GetType().Name & ": " & ex.Message)
        End Try
        Console.WriteLine("PRINT_PAGE_UNIT failures=" & failures.ToString())
        Return If(failures = 0, 0, 1)
    End Function
End Module
