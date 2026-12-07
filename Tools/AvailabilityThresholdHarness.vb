Option Strict On
Option Explicit On

Imports System
Imports System.IO
Imports System.Web
Imports System.Web.SessionState

' Harness del task CATALOG-AVAILABILITY-THRESHOLD-1A: AvailabilityDisplayHelper REALE con sessioni finte.
' "Pochi pezzi" usa solo la soglia dell'azienda (Session DispoMinima, default 2), mai ScortaMinima della riga (decisione PO 07/12/2026).
Module AvailabilityThresholdHarness
    Private _failures As Integer

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        If condition Then
            Console.WriteLine("PASS " & code)
        Else
            _failures += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    ' Visitatore autenticato della stessa azienda, modo a numeri (2), soglia dell'azienda dispoMinima (Nothing = assente).
    Private Function NewContext(ByVal dispoMinima As Object) As HttpContext
        Dim context As New HttpContext(New HttpRequest("", "http://localhost/", ""), New HttpResponse(New StringWriter()))
        Dim container As New HttpSessionStateContainer("synthetic", New SessionStateItemCollection(),
            New HttpStaticObjectsCollection(), 20, True, HttpCookieMode.UseCookies, SessionStateMode.InProc, False)
        SessionStateUtility.AddHttpSessionStateToContext(context, container)
        context.Session("DispoTipo") = 2
        context.Session("LoginId") = 7
        context.Session("AziendaID") = 1
        context.Session("AuthenticatedAziendaID") = 1
        If dispoMinima IsNot Nothing Then context.Session("DispoMinima") = dispoMinima
        Return context
    End Function

    ' Riga con netto = giacenza - impegnata, nessun arrivo.
    Private Function Row(ByVal stock As Decimal, ByVal committed As Decimal, ByVal reorderMinimum As Decimal) As System.Data.DataRow
        Dim table As New System.Data.DataTable()
        table.Columns.Add("Giacenza", GetType(Decimal)) : table.Columns.Add("Impegnata", GetType(Decimal))
        table.Columns.Add("InOrdine", GetType(Decimal)) : table.Columns.Add("Disponibilita", GetType(Decimal))
        table.Columns.Add("ScortaMinima", GetType(Decimal))
        Dim dr As System.Data.DataRow = table.NewRow()
        dr("Giacenza") = stock : dr("Impegnata") = committed : dr("InOrdine") = 0D : dr("Disponibilita") = stock - committed : dr("ScortaMinima") = reorderMinimum
        table.Rows.Add(dr)
        Return dr
    End Function

    Private Function Status(ByVal dr As System.Data.DataRow, ByVal ctx As HttpContext) As String
        Return AvailabilityDisplayHelper.BuildFromDataItem(dr, ctx).StatusText
    End Function

    Function Main() As Integer
        Dim t5 As HttpContext = NewContext(5)
        Check(Status(Row(11D, 7D, 1D), t5) = "Pochi pezzi", "01_REORDER_MINIMUM_BELOW_TENANT_IGNORED")
        Check(Status(Row(15D, 7D, 10D), t5) = "Disponibile", "02_REORDER_MINIMUM_ABOVE_TENANT_IGNORED")
        Check(Status(Row(12D, 7D, 0D), t5) = "Pochi pezzi", "03_NET_EQUAL_TO_TENANT_IS_LOW")
        Check(Status(Row(13D, 7D, 0D), t5) = "Disponibile", "04_NET_ABOVE_TENANT_IS_AVAILABLE")
        Check(Status(Row(9D, 7D, 10D), NewContext(Nothing)) = "Pochi pezzi" AndAlso Status(Row(10D, 7D, 10D), NewContext(Nothing)) = "Disponibile", "05_NO_TENANT_THRESHOLD_USES_2")
        Check(Status(Row(9D, 7D, 10D), NewContext(0)) = "Pochi pezzi" AndAlso Status(Row(10D, 7D, 10D), NewContext(0)) = "Disponibile", "06_ZERO_TENANT_THRESHOLD_USES_2")
        Dim explicitModel As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItemExplicit(Row(15D, 7D, 10D), 2, 5D)
        Check(explicitModel.StatusText = "Disponibile" AndAlso explicitModel.LowStockThreshold = 5D, "07_EXPLICIT_USES_TENANT_ONLY")
        Check(AvailabilityDisplayHelper.BuildFromDataItemExplicit(Row(9D, 7D, 10D), 2, 0D).LowStockThreshold = 2D, "08_EXPLICIT_DEFAULT_2")
        ' Due aziende con soglie diverse, stessa riga: ognuna la sua soglia.
        Check(Status(Row(11D, 7D, 0D), NewContext(5)) = "Pochi pezzi" AndAlso Status(Row(11D, 7D, 0D), NewContext(3)) = "Disponibile", "09_TWO_COMPANIES_OWN_THRESHOLD")
        ' Testo visibile e ARIA dallo stesso stato.
        Dim html As String = AvailabilityDisplayHelper.BuildFromDataItem(Row(15D, 7D, 10D), t5).Html
        Check(html.Contains("role=""status"" aria-label=""Disponibili: 8. Impegnati: 7. In arrivo: 0. Disponibile""") AndAlso html.Contains(">Disponibile<") AndAlso Not html.Contains("Pochi pezzi"), "10_HTML_TEXT_AND_ARIA_AGREE")

        Console.WriteLine("FAILURES=" & _failures.ToString())
        Return If(_failures = 0, 0, 1)
    End Function
End Module
