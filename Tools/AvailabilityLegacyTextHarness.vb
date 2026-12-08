Option Strict On
Option Explicit On

Imports System
Imports System.IO
Imports System.Web
Imports System.Web.SessionState

' Harness del task AVAILABILITY-LEGACY-TEXT-1A: AvailabilityDisplayHelper REALE con sessioni finte.
' Con il modo a parole (ospiti, aziende a parole) il testo dice "Pochi pezzi" con la soglia dell'azienda, come il distintivo
' (decisione PO 03/12/2026: stessa regola ovunque).
Module AvailabilityLegacyTextHarness
    Private _failures As Integer

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        If condition Then
            Console.WriteLine("PASS " & code)
        Else
            _failures += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    ' dispoTipo 2 + loginId > 0 = autenticato con i numeri; loginId Nothing = ospite (sempre parole).
    Private Function NewContext(ByVal dispoMinima As Object, ByVal loginId As Object) As HttpContext
        Dim context As New HttpContext(New HttpRequest("", "http://localhost/", ""), New HttpResponse(New StringWriter()))
        Dim container As New HttpSessionStateContainer("synthetic", New SessionStateItemCollection(),
            New HttpStaticObjectsCollection(), 20, True, HttpCookieMode.UseCookies, SessionStateMode.InProc, False)
        SessionStateUtility.AddHttpSessionStateToContext(context, container)
        context.Session("DispoTipo") = 2
        context.Session("AziendaID") = 1
        If loginId IsNot Nothing Then
            context.Session("LoginId") = loginId
            context.Session("AuthenticatedAziendaID") = 1
        End If
        If dispoMinima IsNot Nothing Then context.Session("DispoMinima") = dispoMinima
        Return context
    End Function

    Private Function Row(ByVal stock As Decimal, ByVal committed As Decimal, ByVal incoming As Decimal, ByVal arrival As String) As System.Data.DataRow
        Dim table As New System.Data.DataTable()
        table.Columns.Add("Giacenza", GetType(Decimal)) : table.Columns.Add("Impegnata", GetType(Decimal))
        table.Columns.Add("InOrdine", GetType(Decimal)) : table.Columns.Add("Disponibilita", GetType(Decimal))
        table.Columns.Add("Arrivo", GetType(String))
        Dim dr As System.Data.DataRow = table.NewRow()
        dr("Giacenza") = stock : dr("Impegnata") = committed : dr("InOrdine") = incoming : dr("Disponibilita") = stock - committed : dr("Arrivo") = arrival
        table.Rows.Add(dr)
        Return dr
    End Function

    Function Main() As Integer
        Dim guest5 As HttpContext = NewContext(5, Nothing)
        Dim g4 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(11D, 7D, 0D, ""), guest5)
        Check(g4.DisplayMode = 1 AndAlso g4.Text = "Pochi pezzi" AndAlso g4.LegacyText = "Pochi pezzi" AndAlso g4.StatusText = "Pochi pezzi", "01_GUEST_NET_4_THRESHOLD_5_TEXT_LOW")
        Check(AvailabilityDisplayHelper.BuildText(Row(12D, 7D, 0D, ""), guest5) = "Pochi pezzi", "02_GUEST_NET_EQUAL_THRESHOLD_TEXT_LOW")
        Check(AvailabilityDisplayHelper.BuildText(Row(13D, 7D, 0D, ""), guest5) = "Disponibile", "03_GUEST_NET_ABOVE_THRESHOLD_TEXT_AVAILABLE")
        Check(AvailabilityDisplayHelper.BuildText(Row(1D, 0D, 0D, ""), guest5) = "Pochi pezzi", "04_GUEST_ONE_PIECE_TEXT_LOW")
        ' Due aziende con soglie diverse, stessa riga.
        Check(AvailabilityDisplayHelper.BuildText(Row(11D, 7D, 0D, ""), NewContext(3, Nothing)) = "Disponibile", "05_OTHER_COMPANY_THRESHOLD_3_TEXT_AVAILABLE")
        ' Soglia assente: 2 come il distintivo.
        Check(AvailabilityDisplayHelper.BuildText(Row(2D, 0D, 0D, ""), NewContext(Nothing, Nothing)) = "Pochi pezzi" AndAlso
              AvailabilityDisplayHelper.BuildText(Row(3D, 0D, 0D, ""), NewContext(Nothing, Nothing)) = "Disponibile", "06_DEFAULT_THRESHOLD_2")
        ' Percorso esplicito (modo 1) e percorso a valori con soglia 0 = soglia dell'azienda.
        Dim e4 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItemExplicit(Row(11D, 7D, 0D, ""), 1, 5D)
        Check(e4.Text = "Pochi pezzi" AndAlso e4.LegacyText = "Pochi pezzi", "07_EXPLICIT_MODE1_TEXT_LOW")
        Dim v4 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromValues(11D, 0D, 7D, 0D, 0D, guest5)
        Check(v4.Text = "Pochi pezzi" AndAlso v4.LegacyText = "Pochi pezzi", "08_VALUES_SESSION_THRESHOLD_TEXT_LOW")
        Dim x4 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromValuesExplicit(11D, 0D, 7D, 0D, 5D, 1)
        Check(x4.Text = "Pochi pezzi", "09_VALUES_EXPLICIT_TEXT_LOW")
        ' Sotto un pezzo i testi restano quelli di prima.
        Check(AvailabilityDisplayHelper.BuildText(Row(1D, 1D, 3D, "15/12/2026"), guest5) = "In arrivo: 15/12/2026", "10_ARRIVAL_DATE_TEXT_UNCHANGED")
        Check(AvailabilityDisplayHelper.BuildText(Row(1D, 1D, 3D, ""), guest5) = "In ordine", "11_INCOMING_TEXT_UNCHANGED")
        Check(AvailabilityDisplayHelper.BuildText(Row(0D, 0D, 0D, ""), guest5) = "Verifica disponibilita", "12_NONE_TEXT_UNCHANGED")
        ' Autenticato con i numeri: testo invariato.
        Dim a4 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(11D, 7D, 0D, ""), NewContext(5, 7))
        Check(a4.DisplayMode = 2 AndAlso a4.Text = "Disponibilità: 4; Impegnati: 7; In Arrivo: 0; Pochi pezzi", "13_NUMERIC_TEXT_UNCHANGED")
        ' Il distintivo e l'acquistabilita non cambiano.
        Check(g4.IsAvailable AndAlso g4.Html.Contains(">Pochi pezzi<") AndAlso g4.StatusToneClass = "is-low", "14_BADGE_AND_PURCHASABLE_UNCHANGED")
        ' Soglia dell'azienda per chi non costruisce un modello (suggerimenti).
        Check(AvailabilityDisplayHelper.TenantLowStockThreshold(guest5) = 5D AndAlso AvailabilityDisplayHelper.TenantLowStockThreshold(NewContext(Nothing, Nothing)) = 2D AndAlso
              AvailabilityDisplayHelper.TenantLowStockThreshold(Nothing) = 2D, "15_TENANT_THRESHOLD_PUBLIC")
        Check(AvailabilityDisplayHelper.TenantLowStockThreshold(NewContext(0, Nothing)) = 2D AndAlso
              AvailabilityDisplayHelper.TenantLowStockThreshold(NewContext("abc", Nothing)) = 2D, "16_TENANT_THRESHOLD_ZERO_OR_INVALID_IS_2")
        ' Una sola regola: almeno 1 pezzo intero e non oltre la soglia.
        Check(Not AvailabilityDisplayHelper.IsLowStock(0.99999D, 5D) AndAlso AvailabilityDisplayHelper.IsLowStock(1D, 5D) AndAlso
              AvailabilityDisplayHelper.IsLowStock(5D, 5D) AndAlso Not AvailabilityDisplayHelper.IsLowStock(5.00001D, 5D) AndAlso
              Not AvailabilityDisplayHelper.IsLowStock(0D, 5D), "17_IS_LOW_STOCK_BOUNDS")
        ' Autenticato ma azienda a parole (DispoTipo 1): parole con la soglia.
        Dim words As HttpContext = NewContext(5, 7)
        words.Session("DispoTipo") = 1
        Check(AvailabilityDisplayHelper.BuildText(Row(11D, 7D, 0D, ""), words) = "Pochi pezzi", "18_AUTHENTICATED_WORDS_MODE_TEXT_LOW")
        ' Disponibilita memorizzata diversa dal netto: conta il netto (4), non il valore memorizzato.
        Dim stale As System.Data.DataRow = Row(11D, 7D, 0D, "")
        stale("Disponibilita") = 50D
        Check(AvailabilityDisplayHelper.BuildText(stale, guest5) = "Pochi pezzi", "19_STORED_AVAILABILITY_IGNORED")

        Console.WriteLine("FAILURES=" & _failures.ToString())
        Return If(_failures = 0, 0, 1)
    End Function
End Module
