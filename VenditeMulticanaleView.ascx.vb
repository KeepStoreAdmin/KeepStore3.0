Option Strict On
Option Explicit On

Imports System

' U02: presentazione del riepilogo già filtrato lato server per azienda e account autorizzati.
Partial Class KeepStoreMarketplaceSalesView
    Inherits System.Web.UI.UserControl

    Public Sub BindSales(ByVal summary As MarketplaceSalesSummary)
        If summary Is Nothing OrElse summary.Outcome <> MarketplaceSalesOutcome.Ready OrElse
           summary.Orders Is Nothing OrElse summary.Stocks Is Nothing OrElse summary.LinkedOffers Is Nothing Then
            Throw New ArgumentException("Riepilogo Vendite multicanale non disponibile.")
        End If

        SalesRows.DataSource = summary.Orders
        SalesRows.DataBind()
        NoOrders.Visible = summary.Orders.Rows.Count = 0
        OrdersAtLimit.Visible = summary.OrdersAtLimit

        StockRows.DataSource = summary.Stocks
        StockRows.DataBind()
        NoStocks.Visible = summary.Stocks.Rows.Count = 0
        StocksAtLimit.Visible = summary.StocksAtLimit

        LinkedOfferRows.DataSource = summary.LinkedOffers
        LinkedOfferRows.DataBind()
        Dim hasLinkedOffers As Boolean = summary.LinkedOffers.Rows.Count > 0
        LinkedOffersTable.Visible = hasLinkedOffers
        NoLinkedOffers.Visible = Not hasLinkedOffers
        LinkedOffersAtLimit.Visible = summary.LinkedOffersAtLimit
    End Sub
End Class
