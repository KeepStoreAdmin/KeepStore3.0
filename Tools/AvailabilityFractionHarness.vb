Option Strict On
Option Explicit On

Imports System
Imports System.IO
Imports System.Web
Imports System.Web.SessionState

' Harness del task AVAILABILITY-FRACTION-TEXT-1A: AvailabilityDisplayHelper REALE con sessioni finte.
' Il carrello vende pezzi interi: con netto (Giacenza - Impegnata) sotto 1 pezzo lo stato non e "Disponibile" / "Pochi pezzi"
' e IsAvailable e falso; i numeri mostrati a chi e loggato restano quelli veri.
Module AvailabilityFractionHarness
    Private _failures As Integer

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        If condition Then
            Console.WriteLine("PASS " & code)
        Else
            _failures += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    ' authenticated = True: visitatore autenticato della stessa azienda, modo a numeri (2); False: ospite (modo 1). Soglia dell'azienda 5.
    Private Function NewContext(ByVal authenticated As Boolean) As HttpContext
        Dim context As New HttpContext(New HttpRequest("", "http://localhost/", ""), New HttpResponse(New StringWriter()))
        Dim container As New HttpSessionStateContainer("synthetic", New SessionStateItemCollection(),
            New HttpStaticObjectsCollection(), 20, True, HttpCookieMode.UseCookies, SessionStateMode.InProc, False)
        SessionStateUtility.AddHttpSessionStateToContext(context, container)
        context.Session("DispoTipo") = 2
        context.Session("AziendaID") = 1
        context.Session("DispoMinima") = 5
        If authenticated Then
            context.Session("LoginId") = 7
            context.Session("AuthenticatedAziendaID") = 1
        End If
        Return context
    End Function

    Private Function Row(ByVal stock As Decimal, ByVal committed As Decimal, ByVal incoming As Decimal, ByVal arrival As String) As System.Data.DataRow
        Return Row(stock, committed, incoming, arrival, stock - committed)
    End Function

    ' stored = Disponibilita memorizzata nella riga, anche diversa dal netto (non deve contare).
    Private Function Row(ByVal stock As Decimal, ByVal committed As Decimal, ByVal incoming As Decimal, ByVal arrival As String, ByVal stored As Decimal) As System.Data.DataRow
        Dim table As New System.Data.DataTable()
        table.Columns.Add("Giacenza", GetType(Decimal)) : table.Columns.Add("Impegnata", GetType(Decimal))
        table.Columns.Add("InOrdine", GetType(Decimal)) : table.Columns.Add("Disponibilita", GetType(Decimal))
        table.Columns.Add("Arrivo", GetType(String))
        Dim dr As System.Data.DataRow = table.NewRow()
        dr("Giacenza") = stock : dr("Impegnata") = committed : dr("InOrdine") = incoming : dr("Disponibilita") = stored
        dr("Arrivo") = arrival
        table.Rows.Add(dr)
        Return dr
    End Function

    Function Main() As Integer
        Dim guest As HttpContext = NewContext(False)
        Dim user As HttpContext = NewContext(True)

        ' Netto 0,5 senza arrivi.
        Dim g05 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.5D, 0D, ""), guest)
        Check(g05.StatusText = "Non disponibile" AndAlso Not g05.IsAvailable, "01_NET_HALF_NOT_AVAILABLE")
        Check(g05.Text = "Verifica disponibilita" AndAlso g05.LegacyText = "Verifica disponibilita", "02_NET_HALF_GUEST_TEXT_NOT_AVAILABLE")
        Check(g05.Html.Contains("aria-label=""Disponibilita: Non disponibile""") AndAlso g05.Html.Contains("<span class=""ks-availability__status-text"">Non disponibile</span>") AndAlso Not g05.Html.Contains("Pochi pezzi"), "03_NET_HALF_GUEST_HTML")
        ' Netto 0,5 con merce in arrivo.
        Dim g05in As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.5D, 3D, ""), guest)
        Check(g05in.StatusText = "In arrivo" AndAlso Not g05in.IsAvailable AndAlso g05in.Text = "In ordine", "04_NET_HALF_WITH_INCOMING")
        Dim g05date As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.5D, 3D, "15/12/2026"), guest)
        Check(g05date.Text = "In arrivo: 15/12/2026", "05_NET_HALF_ARRIVAL_DATE")
        ' Netto appena sotto 1.
        Dim g099 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.00001D, 0D, ""), guest)
        Check(g099.StatusText = "Non disponibile" AndAlso Not g099.IsAvailable, "06_NET_JUST_BELOW_ONE")
        ' Netto 1 e sopra: invariati.
        Dim g1 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0D, 0D, ""), guest)
        Check(g1.StatusText = "Pochi pezzi" AndAlso g1.IsAvailable AndAlso g1.Text = "Pochi pezzi", "07_NET_ONE_LOW_STOCK")
        Dim g15 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(2D, 0.5D, 0D, ""), guest)
        Check(g15.StatusText = "Pochi pezzi" AndAlso g15.IsAvailable, "08_NET_ONE_AND_HALF_LOW_STOCK")
        Dim g6 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(6D, 0D, 0D, ""), guest)
        Check(g6.StatusText = "Disponibile" AndAlso g6.IsAvailable, "09_NET_SIX_AVAILABLE")
        Dim g0 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(0D, 0D, 0D, ""), guest)
        Check(g0.StatusText = "Non disponibile" AndAlso Not g0.IsAvailable AndAlso g0.Text = "Verifica disponibilita", "10_NET_ZERO_UNCHANGED")
        ' Modo 2 (autenticato): numero vero, stato non disponibile.
        Dim u05 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.5D, 0D, ""), user)
        Check(u05.DisplayMode = 2 AndAlso u05.AvailableQtyText = "0.5" AndAlso u05.StatusText = "Non disponibile" AndAlso Not u05.IsAvailable, "11_MODE2_HALF_NUMBER_AND_STATUS")
        Check(u05.Html.Contains("aria-label=""Disponibili: 0.5. Impegnati: 0.5. In arrivo: 0. Non disponibile"""), "12_MODE2_HALF_ARIA")
        ' Percorso a valori e percorso esplicito: stessa soglia.
        Dim v05 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromValues(1D, 0D, 0.5D, 0D, 0D, guest)
        Check(v05.StatusText = "Non disponibile" AndAlso Not v05.IsAvailable AndAlso v05.Text <> "Disponibile", "13_VALUES_PATH_HALF")
        Dim e05 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItemExplicit(Row(1D, 0.5D, 0D, ""), 1, 5D)
        Check(e05.StatusText = "Non disponibile" AndAlso Not e05.IsAvailable AndAlso e05.Text = "Verifica disponibilita", "14_EXPLICIT_PATH_HALF")
        Dim x05 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromValuesExplicit(1D, 0D, 0.5D, 0D, 5D, 1)
        Check(x05.StatusText = "Non disponibile" AndAlso Not x05.IsAvailable AndAlso x05.LegacyText = "Verifica disponibilita", "15_VALUES_EXPLICIT_PATH_HALF")

        ' Numero al confine: 0,99999 si mostra 0.99 (troncato), mai "1" accanto a "Non disponibile"; interi invariati.
        Dim u099 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.00001D, 0D, ""), user)
        Check(u099.AvailableQtyText = "0.99" AndAlso u099.StatusText = "Non disponibile", "17_MODE2_BOUNDARY_TRUNCATED")
        Dim u7 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(11D, 4D, 0D, ""), user)
        Check(u7.AvailableQtyText = "7" AndAlso u7.StatusText = "Disponibile", "18_MODE2_INTEGER_UNCHANGED")

        ' Disponibilita memorizzata 2 con netto 0,5: conta il netto.
        Dim s05 As AvailabilityDisplayModel = AvailabilityDisplayHelper.BuildFromDataItem(Row(1D, 0.5D, 0D, "", 2D), guest)
        Check(s05.StatusText = "Non disponibile" AndAlso Not s05.IsAvailable AndAlso s05.Text <> "Disponibile", "16_STORED_AVAILABILITY_IGNORED")

        Console.WriteLine("FAILURES=" & _failures.ToString())
        Return If(_failures = 0, 0, 1)
    End Function
End Module
