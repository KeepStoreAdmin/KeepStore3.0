Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' Regole di spedizione del carrello (CART-SHIPPING-ESTIMATE-1A): una sola copia per il passo di consegna di carrello.aspx,
' per la stima nel riepilogo del carrello e per l'aggiornamento della stima dopo un cambio di quantita. Solo letture.

Public Class CartShippingTotals
    Public HasItems As Boolean
    Public TotalNet As Decimal
    Public TotalGross As Decimal
    Public FreeShippingNet As Decimal
    Public FreeShippingGross As Decimal
    Public QualifyingNet As Decimal
    Public QualifyingGross As Decimal
    Public TotalWeight As Decimal
    Public AllItemsFreeShipping As Boolean
End Class

Public Class CartShippingChoice
    Public CarrierId As Integer
    Public CarrierName As String = String.Empty
    ' Costo netto del vettore, come nelle tariffe.
    Public NetCost As Decimal
    Public IsPromo As Boolean
End Class

Public Class CartShippingEstimate
    Public AmountText As String = String.Empty
    Public DetailText As String = String.Empty
    ' Vuoto quando non c'e una promozione attiva o la soglia e gia raggiunta.
    Public GoalText As String = String.Empty
End Class

Public NotInheritable Class CartShippingRules
    ' Vettori ordinari offerti per azienda e peso. Senza ORDER BY: l'ordine mostrato al cliente resta quello del database.
    Public Const StandardRatesSql As String =
        "SELECT vvettoricosti.Ordinamento, vvettoricosti.Informazioni, vvettoricosti.Descrizione, vvettoricosti.id, vvettoricosti.Abilitato, vvettoricosti.Web, vvettoricosti.Predefinito, vvettoricosti.AssicurazionePercentuale, vvettoricosti.AssicurazioneMinimo, vvettoricosti.ContrassegnoPercentuale, vvettoricosti.ContrassegnoFisso, vvettoricosti.ContrassegnoMinimo, vvettoricosti.Img, MIN(vvettoricosti.PesoMax) AS PesoMax, MIN(vvettoricosti.CostoFisso) AS CostoFisso FROM vvettoricosti INNER JOIN vettoricosti ON vvettoricosti.id = vettoricosti.VettoriId WHERE (vvettoricosti.Abilitato = 1) AND (vvettoricosti.Web = 1) AND (vvettoricosti.PesoMax >= @Peso) AND (vvettoricosti.AziendeId = @AziendaId) AND (vettoricosti.Soglia_Minima <= 0) GROUP BY vvettoricosti.Ordinamento, vvettoricosti.Descrizione, vvettoricosti.id, vvettoricosti.Abilitato, vvettoricosti.Web, vvettoricosti.Predefinito, vvettoricosti.AssicurazionePercentuale, vvettoricosti.ContrassegnoPercentuale, vvettoricosti.ContrassegnoFisso HAVING (vvettoricosti.id >= 0)"

    ' Vettori in promozione attivi oggi per azienda e listino (@Param1).
    Public Const PromoRatesSql As String =
        "SELECT vettori.id, vettori.CostoMinimo, vettori.Descrizione, vettori.Informazioni, vettori.Ordinamento, vettori.Predefinito, vettori.AssicurazionePercentuale, vettori.AssicurazioneMinimo, vettori.ContrassegnoPercentuale, vettori.ContrassegnoFisso, vettori.ContrassegnoMinimo, vettori.Promo_Data_Fine, vettori.Promo_Data_Inizio, vettori.Img, vettoricosti.CostoFisso, vettoricosti.Costo_Percentuale, vettoricosti.Soglia_Minima, vettoricosti.PesoMax FROM vettoricosti INNER JOIN vettori ON vettoricosti.VettoriId = vettori.id WHERE (vettori.Abilitato = 1) AND (vettori.Web = 1) AND (vettori.AziendeId = @AziendaId) AND (vettori.Promo = 1) AND (vettori.Promo_Data_Inizio <= CURDATE()) AND (vettori.Promo_Data_Fine >= CURDATE()) AND (LOCATE(CONCAT(';', @Param1, ';'), CONCAT(';', COALESCE(vettori.Listini_Abilitati,''), ';')) > 0) GROUP BY vettori.id, vettori.CostoMinimo, vettori.Descrizione, vettori.Informazioni, vettori.Ordinamento, vettori.Predefinito, vettori.AssicurazionePercentuale, vettori.AssicurazioneMinimo, vettori.ContrassegnoPercentuale, vettori.ContrassegnoFisso, vettori.ContrassegnoMinimo, vettori.Img, vettoricosti.CostoFisso, vettoricosti.Costo_Percentuale, vettoricosti.PesoMax, vettoricosti.Soglia_Minima, vettori.Listini_Abilitati, vettori.Promo_Data_Inizio, vettori.Promo_Data_Fine ORDER BY vettoricosti.Soglia_Minima"

    Private Sub New()
    End Sub

    Public Shared Function RoundMoney(ByVal value As Decimal) As Decimal
        Return Math.Round(value, 2, MidpointRounding.AwayFromZero)
    End Function

    ' Corrispondenza storica del vettore usato quando tutti gli articoli sono a spedizione gratuita; non e una regola nuova.
    Public Shared Function SpecialFreeCarrierId(ByVal companyId As Integer) As Integer
        Return If(companyId = 1, -1, -2)
    End Function

    Public Shared Function TryReadColumn(ByVal row As DataRow, ByVal column As String, ByRef value As Decimal) As Boolean
        value = 0D
        If row Is Nothing OrElse row.Table Is Nothing OrElse Not row.Table.Columns.Contains(column) Then Return False
        Dim raw As Object = row(column)
        If raw Is Nothing OrElse raw Is DBNull.Value Then Return False
        Select Case Type.GetTypeCode(raw.GetType())
            Case TypeCode.Byte, TypeCode.SByte, TypeCode.Int16, TypeCode.UInt16, TypeCode.Int32, TypeCode.UInt32,
                 TypeCode.Int64, TypeCode.UInt64, TypeCode.Single, TypeCode.Double, TypeCode.Decimal
                Try
                    value = Convert.ToDecimal(raw, CultureInfo.InvariantCulture)
                    Return True
                Catch ex As OverflowException
                    Return False
                End Try
        End Select
        Return Decimal.TryParse(Convert.ToString(raw, CultureInfo.InvariantCulture),
                                NumberStyles.Float, CultureInfo.InvariantCulture, value)
    End Function

    Private Shared Function TryReadLineValue(ByVal row As DataRow, ByVal amountColumn As String,
                                             ByVal unitColumn As String, ByRef value As Decimal) As Boolean
        value = 0D
        If row Is Nothing OrElse row.Table Is Nothing Then Return False
        If row.Table.Columns.Contains(amountColumn) AndAlso Not row.IsNull(amountColumn) Then
            Return TryReadColumn(row, amountColumn, value)
        End If
        Dim quantity As Decimal
        Dim unitValue As Decimal
        If Not TryReadColumn(row, "Qnt", quantity) OrElse Not TryReadColumn(row, unitColumn, unitValue) Then Return False
        value = quantity * unitValue
        Return True
    End Function

    ' Peso e importi del carrello che decidono le tariffe. False se manca un dato: nessuna tariffa si deduce da un dato assente.
    Public Shared Function TryBuildTotals(ByVal cart As CartAuthoritativeReadModel, ByRef totals As CartShippingTotals) As Boolean
        totals = Nothing
        If cart Is Nothing OrElse Not cart.HasOwner OrElse Not cart.LoadSucceeded Then Return False
        Dim items As DataTable = cart.GetAllItems()
        Dim freeItems As DataTable = cart.GetFreeShippingItems()
        Dim standardItems As DataTable = cart.GetStandardItems()
        If items Is Nothing OrElse freeItems Is Nothing OrElse standardItems Is Nothing OrElse
           items.Rows.Count = 0 Then Return False
        Dim current As New CartShippingTotals() With {
            .HasItems = True, .AllItemsFreeShipping = standardItems.Rows.Count = 0
        }
        Dim checkedNet As Decimal = 0D
        Dim checkedGross As Decimal = 0D
        For Each row As DataRow In items.Rows
            Dim quantity As Decimal
            Dim amount As Decimal
            Dim grossAmount As Decimal
            Dim weight As Decimal
            If Not TryReadColumn(row, "Qnt", quantity) OrElse quantity <= 0D OrElse
               Not TryReadLineValue(row, "Importo", "Prezzo", amount) OrElse
               Not TryReadLineValue(row, "ImportoIvato", "PrezzoIvato", grossAmount) OrElse
               Not TryReadLineValue(row, "PesoRiga", "Peso", weight) OrElse weight < 0D Then Return False
            checkedNet += amount
            checkedGross += grossAmount
            current.TotalWeight += weight
        Next
        current.TotalNet = cart.TotalNet
        current.TotalGross = cart.TotalGross
        If current.TotalNet <> checkedNet OrElse current.TotalGross <> checkedGross Then Return False
        For Each row As DataRow In freeItems.Rows
            Dim amount As Decimal
            Dim grossAmount As Decimal
            If Not TryReadLineValue(row, "Importo", "Prezzo", amount) OrElse
               Not TryReadLineValue(row, "ImportoIvato", "PrezzoIvato", grossAmount) Then Return False
            current.FreeShippingNet += amount
            current.FreeShippingGross += grossAmount
        Next
        current.QualifyingNet = current.TotalNet - current.FreeShippingNet
        current.QualifyingGross = RoundMoney(current.TotalGross - current.FreeShippingGross)
        totals = current
        Return True
    End Function

    ' Promozione utilizzabile: soglia raggiunta (lorda se gestita con CostoMinimo, altrimenti netta) e peso entro il massimo.
    Public Shared Function IsPromoEligible(ByVal row As DataRow, ByVal totals As CartShippingTotals,
                                           ByRef percent As Decimal) As Boolean
        percent = 0D
        Dim deliveryId As Decimal
        Dim managedThreshold As Decimal = 0D
        Dim maxWeight As Decimal
        If row Is Nothing OrElse totals Is Nothing OrElse
           Not TryReadColumn(row, "id", deliveryId) OrElse deliveryId = 0D OrElse
           Not row.Table.Columns.Contains("CostoMinimo") OrElse
           Not TryReadColumn(row, "PesoMax", maxWeight) OrElse
           Not TryReadColumn(row, "Costo_Percentuale", percent) Then Return False
        If Not row.IsNull("CostoMinimo") AndAlso
           Not TryReadColumn(row, "CostoMinimo", managedThreshold) Then Return False
        Dim thresholdEligible As Boolean
        If managedThreshold > 0D Then
            Dim threshold As Decimal = RoundMoney(managedThreshold)
            thresholdEligible = threshold > 0D AndAlso totals.QualifyingGross >= threshold
        Else
            Dim legacyThreshold As Decimal
            If Not TryReadColumn(row, "Soglia_Minima", legacyThreshold) Then Return False
            thresholdEligible = legacyThreshold <= totals.QualifyingNet
        End If
        Return thresholdEligible AndAlso maxWeight >= totals.TotalWeight
    End Function

    ' Soglia (lorda) di una promozione davvero gratuita e compatibile col peso; Nothing negli altri casi.
    Public Shared Function FreeGoalThreshold(ByVal row As DataRow, ByVal totals As CartShippingTotals) As Nullable(Of Decimal)
        Dim threshold As Decimal
        Dim fixedCost As Decimal
        Dim percent As Decimal
        Dim maxWeight As Decimal
        Dim deliveryId As Decimal
        If row Is Nothing OrElse totals Is Nothing OrElse
           Not TryReadColumn(row, "id", deliveryId) OrElse deliveryId = 0D OrElse
           Not TryReadColumn(row, "CostoMinimo", threshold) OrElse threshold <= 0D OrElse
           Not TryReadColumn(row, "CostoFisso", fixedCost) OrElse fixedCost <> 0D OrElse
           Not TryReadColumn(row, "Costo_Percentuale", percent) OrElse percent <> 0D OrElse
           Not TryReadColumn(row, "PesoMax", maxWeight) OrElse maxWeight < totals.TotalWeight Then Return Nothing
        threshold = RoundMoney(threshold)
        If threshold <= 0D Then Return Nothing
        Return threshold
    End Function

    ' Vettore ordinario proposto (decisione PO 25/12/2026): quello segnato Predefinito fra gli offerti, altrimenti il primo.
    Public Shared Function PreferredStandardIndex(ByVal defaultFlags As IList(Of Boolean)) As Integer
        If defaultFlags Is Nothing OrElse defaultFlags.Count = 0 Then Return -1
        For index As Integer = 0 To defaultFlags.Count - 1
            If defaultFlags(index) Then Return index
        Next
        Return 0
    End Function

    ' Stesso esito del passo di consegna: vettore ordinario gia scelto, poi promozione utilizzabile, poi vettore proposto.
    ' Nothing se nessun vettore e offerto o se un importo non e certo.
    Public Shared Function Choose(ByVal standardRates As DataTable, ByVal promoRates As DataTable,
                                  ByVal totals As CartShippingTotals, ByVal requestedId As Integer) As CartShippingChoice
        If standardRates Is Nothing OrElse promoRates Is Nothing OrElse totals Is Nothing Then Return Nothing
        Dim flags As New List(Of Boolean)()
        For Each row As DataRow In standardRates.Rows
            Dim id As Decimal
            If requestedId <> 0 AndAlso TryReadColumn(row, "id", id) AndAlso id = requestedId Then Return ToChoice(row, False)
            Dim flag As Decimal
            flags.Add(TryReadColumn(row, "Predefinito", flag) AndAlso flag = 1D)
        Next

        Dim best As DataRow = Nothing
        Dim bestCost As Decimal = 0D
        Dim bestPercent As Decimal = 0D
        For Each row As DataRow In promoRates.Rows
            Dim percent As Decimal
            If Not IsPromoEligible(row, totals, percent) Then Continue For
            Dim cost As Decimal
            If percent > 0D Then
                cost = RoundMoney(totals.QualifyingNet / 100D * percent)
            ElseIf Not TryReadColumn(row, "CostoFisso", cost) Then
                Return Nothing
            End If
            If best Is Nothing OrElse cost < bestCost Then
                best = row
                bestCost = cost
                bestPercent = percent
            End If
        Next
        If best IsNot Nothing Then
            ' La griglia del checkout mostra il costo fisso anche per una tariffa percentuale: importo non certo, nessuna stima.
            If bestPercent > 0D Then Return Nothing
            Return ToChoice(best, True)
        End If

        Dim preferred As Integer = PreferredStandardIndex(flags)
        If preferred < 0 Then Return Nothing
        Return ToChoice(standardRates.Rows(preferred), False)
    End Function

    Private Shared Function ToChoice(ByVal row As DataRow, ByVal promo As Boolean) As CartShippingChoice
        Dim id As Decimal
        Dim cost As Decimal
        If Not TryReadColumn(row, "id", id) OrElse Not TryReadColumn(row, "CostoFisso", cost) OrElse cost < 0D Then Return Nothing
        Return New CartShippingChoice() With {
            .CarrierId = Decimal.ToInt32(id), .NetCost = cost, .IsPromo = promo,
            .CarrierName = Convert.ToString(row("Descrizione"), CultureInfo.InvariantCulture).Trim(" "c, "-"c)
        }
    End Function

    ' Importo mostrato accanto al vettore nel passo di consegna: netto, oppure con l'IVA dei vettori della sessione.
    Public Shared Function DisplayCost(ByVal netCost As Decimal, ByVal vatIncluded As Boolean, ByVal carrierVat As Decimal) As Decimal
        If Not vatIncluded Then Return netCost
        Return netCost * (carrierVat / 100D + 1D)
    End Function

    ' Stima per la richiesta corrente. Nothing in ogni caso dubbio (profilo assente, dato mancante, errore): mai un importo a zero
    ' al posto di un dato che manca. Non scrive nulla, nemmeno in sessione.
    Public Shared Function TryLoadEstimate(ByVal context As HttpContext) As CartShippingEstimate
        Try
            Return LoadEstimate(context)
        Catch ex As Exception
            Try
                KeepStoreLog.Error("cart-shipping-estimate", "Shipping estimate unavailable. Error type: " & ex.GetType().Name & ".", Nothing, context)
            Catch
            End Try
            Return Nothing
        End Try
    End Function

    Private Shared Function LoadEstimate(ByVal context As HttpContext) As CartShippingEstimate
        If context Is Nothing OrElse context.Session Is Nothing Then Return Nothing
        Dim price As StorefrontPriceDisplayContext = StorefrontPriceDisplayContextProvider.GetCurrent(context)
        If price Is Nothing Then
            ' Richiesta senza pagina master (cambio di quantita): stessi controlli su host, azienda e listino degli altri endpoint.
            price = CompareCommercialSnapshotHandler.InitializePriceContext(context, StorefrontSeoTenantContext.Resolve(context))
        End If
        If price Is Nothing Then Return Nothing
        Dim owner As CartStorefrontOwnerScope = CartStorefrontOwnerContext.Resolve(context)
        If owner Is Nothing OrElse owner.CompanyId <> price.CompanyId OrElse owner.Listino <> price.PriceListId Then Return Nothing

        Dim vatIncluded As Boolean = price.DisplayMode = StorefrontVatDisplayMode.VatIncluded
        Dim carrierVat As Decimal = 0D
        If vatIncluded Then
            If price.VatOverride.HasValue Then
                carrierVat = price.VatOverride.Value
            ElseIf context.Session("Iva_Vettori") Is Nothing Then
                Return Nothing
            Else
                carrierVat = Convert.ToDecimal(context.Session("Iva_Vettori"), CultureInfo.InvariantCulture)
            End If
            If carrierVat < 0D Then Return Nothing
        End If

        Dim totals As CartShippingTotals = Nothing
        If Not TryBuildTotals(CartAuthoritativeReadModel.GetCurrent(context), totals) Then Return Nothing

        Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
        If settings Is Nothing Then Return Nothing
        Using connection As New MySqlConnection(settings.ConnectionString)
            connection.Open()
            If totals.AllItemsFreeShipping Then
                If Not SpecialFreeCarrierAvailable(connection, price.CompanyId) Then Return Nothing
                Return New CartShippingEstimate() With {.AmountText = "Gratis", .DetailText = "Tutti gli articoli hanno la spedizione gratuita."}
            End If

            Dim standardRates As New DataTable()
            Using command As New MySqlCommand(StandardRatesSql, connection)
                command.Parameters.Add("@Peso", MySqlDbType.Decimal).Value = totals.TotalWeight
                command.Parameters.Add("@AziendaId", MySqlDbType.Int32).Value = price.CompanyId
                Using adapter As New MySqlDataAdapter(command)
                    adapter.Fill(standardRates)
                End Using
            End Using
            Dim promoRates As New DataTable()
            Using command As New MySqlCommand(PromoRatesSql, connection)
                command.Parameters.Add("@Param1", MySqlDbType.VarChar, 20).Value = price.PriceListId.ToString(CultureInfo.InvariantCulture)
                command.Parameters.Add("@AziendaId", MySqlDbType.Int32).Value = price.CompanyId
                Using adapter As New MySqlDataAdapter(command)
                    adapter.Fill(promoRates)
                End Using
            End Using

            Dim choice As CartShippingChoice = Choose(standardRates, promoRates, totals, SavedDeliveryId(context))
            If choice Is Nothing Then Return Nothing
            Return Describe(choice, promoRates, totals, vatIncluded, carrierVat)
        End Using
    End Function

    Public Shared Function Describe(ByVal choice As CartShippingChoice, ByVal promoRates As DataTable, ByVal totals As CartShippingTotals,
                                    ByVal vatIncluded As Boolean, ByVal carrierVat As Decimal) As CartShippingEstimate
        Dim result As New CartShippingEstimate()
        If choice.IsPromo AndAlso choice.NetCost = 0D Then
            result.AmountText = "Gratis"
            result.DetailText = "Hai raggiunto la soglia della spedizione gratuita."
            Return result
        End If
        result.AmountText = UiPriceFormatter.FormatStorefrontValue(DisplayCost(choice.NetCost, vatIncluded, carrierVat))
        result.DetailText = "Stima con " & choice.CarrierName & ", IVA " & If(vatIncluded, "inclusa", "esclusa") &
                            ". Potrai scegliere un altro corriere."
        Dim goal As Nullable(Of Decimal) = Nothing
        For Each row As DataRow In promoRates.Rows
            Dim threshold As Nullable(Of Decimal) = FreeGoalThreshold(row, totals)
            If threshold.HasValue AndAlso (Not goal.HasValue OrElse threshold.Value < goal.Value) Then goal = threshold
        Next
        If goal.HasValue Then
            Dim remaining As Decimal = RoundMoney(goal.Value - totals.QualifyingGross)
            If remaining > 0D Then result.GoalText = "Ti mancano " & UiPriceFormatter.FormatStorefrontValue(remaining) &
                ", IVA inclusa, per ottenere la spedizione gratuita sugli articoli idonei."
        End If
        Return result
    End Function

    ' Vettore della bozza ancora valida: il passo di consegna lo rimette, quindi la stima lo segue.
    Private Shared Function SavedDeliveryId(ByVal context As HttpContext) As Integer
        Dim identity As OrderStorefrontIdentity = OrderStorefrontContext.Resolve(context)
        Dim draft As CheckoutDraftState = Nothing
        If identity Is Nothing OrElse Not identity.IsComplete OrElse
           Not CheckoutDraftService.TryReadSelectionForRetry(context, identity, draft) Then Return 0
        Return draft.DeliveryMethodId
    End Function

    Private Shared Function SpecialFreeCarrierAvailable(ByVal connection As MySqlConnection, ByVal companyId As Integer) As Boolean
        Using command As New MySqlCommand("SELECT COUNT(*) FROM vettori WHERE id=@id AND AziendeId=@aziendaId AND Abilitato=1 AND Web=1", connection)
            command.Parameters.Add("@id", MySqlDbType.Int32).Value = SpecialFreeCarrierId(companyId)
            command.Parameters.Add("@aziendaId", MySqlDbType.Int32).Value = companyId
            Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1
        End Using
    End Function
End Class
