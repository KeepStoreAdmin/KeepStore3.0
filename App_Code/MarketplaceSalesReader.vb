Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Diagnostics
Imports System.Globalization
Imports System.Net
Imports System.Text
Imports MySql.Data.MySqlClient

Public Enum MarketplaceSalesOutcome
    Ready = 0
    Disabled = 1
    NotGranted = 2
    ContractUnavailable = 3
    ReadFailed = 4
End Enum

Public Enum MarketplaceOfferWriteOutcome
    Applied = 0
    Rejected = 1
    Unavailable = 2
End Enum

Public NotInheritable Class MarketplaceSalesSummary
    Public Property Outcome As MarketplaceSalesOutcome
    Public Property Orders As DataTable
    Public Property Stocks As DataTable
    Public Property LinkedOffers As DataTable
    Public Property OrdersAtLimit As Boolean
    Public Property StocksAtLimit As Boolean
    Public Property LinkedOffersAtLimit As Boolean
End Class

Public NotInheritable Class MarketplaceSalesReader
    Public Const SettingPrefix As String = "KeepStore.MarketplaceSales."
    Public Const SupportedContract As String = "i02-release-002"
    Private Const SchemaDigest As String = "d932c51cea9ab1b632db8c5dcb947abdd13f0023789f5a0a5ec48180308d1c2c"
    Private Const FulfillmentMarker As String = "KeepStore Hub release 004 98beeadf3b7203f7b4337e06133cd3fed4c678d7d33b24ef53354da056674854"
    Private Const PublicationMarker As String = "KeepStore Hub release 003 b78288d9b19c15278cc136d5d65d64a07d4b26b54a0548870325572983c26721"
    Private Const PublicationReadProcedure As String = "mh_read_offer_publication"
    Private Const PublicationWriteProcedure As String = "mh_set_offer_publication"
    Private Const RowLimit As Integer = 100
    Private Const MaxAccounts As Integer = 64
    Private Shared ReadOnly MarketItaly As Byte() = Encoding.ASCII.GetBytes("IT")
    Private Shared ReadOnly OfferChannelNames As New Dictionary(Of String, String)(StringComparer.Ordinal) From {
        {"AMAZON", "Amazon"}, {"EBAY", "eBay"}, {"TIKTOK", "TikTok Shop"}}

    Private Sub New()
    End Sub

    Public Shared Function Read(ByVal identity As OrderStorefrontIdentity,
                                Optional ByVal allowOfferChanges As Boolean = False) As MarketplaceSalesSummary
        If identity Is Nothing OrElse Not identity.IsComplete OrElse
           identity.LoginId > Integer.MaxValue OrElse identity.UtentiId > Integer.MaxValue Then
            Return Result(MarketplaceSalesOutcome.NotGranted)
        End If

        Dim targetEnvironment As String = Setting("Environment")
        If Not Same(Setting("Enabled"), "true") OrElse Not Same(Setting("Contract"), SupportedContract) OrElse
           Not Same(Setting("Market"), "IT") OrElse Not Same(Setting("DatabaseScope"), identity.DatabaseScopeKey) OrElse
           Not Same(StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), identity.DatabaseScopeKey) OrElse
           Not (Same(targetEnvironment, "lab") OrElse Same(targetEnvironment, "production")) Then
            Return Result(MarketplaceSalesOutcome.Disabled)
        End If

        Dim db As MySqlConnection = Nothing
        Dim clean As Boolean = False
        Try
            Dim connection As String = SalesConnection(targetEnvironment)
            If String.IsNullOrEmpty(connection) OrElse
               Not Same(StorefrontSeoTenantContext.BuildDatabaseScopeKey(connection), identity.DatabaseScopeKey) Then
                Return Result(MarketplaceSalesOutcome.Disabled)
            End If

            db = New MySqlConnection(connection)
            db.Open()
            Execute(db, "START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY")
            Dim summary As MarketplaceSalesSummary
            Try
                Dim matchEnabled As Boolean = allowOfferChanges AndAlso OfferWriteConnection(identity, "MatchEnabled", "MarketplaceMatchConnectionString").Length > 0
                Dim publicationEnabled As Boolean = allowOfferChanges AndAlso OfferWriteConnection(identity, "PublishEnabled", "MarketplacePublishConnectionString").Length > 0 AndAlso
                    PublicationContractApplied(db, PublicationReadProcedure)
                summary = If(ContractApplied(db), ReadSnapshot(db, identity, targetEnvironment, matchEnabled, publicationEnabled),
                             Result(MarketplaceSalesOutcome.ContractUnavailable))
            Finally
                Execute(db, "ROLLBACK")
            End Try
            clean = True
            Return summary
        Catch failure As MySqlException When failure.Number = 1146 OrElse failure.Number = 1305
            Return Result(MarketplaceSalesOutcome.ContractUnavailable)
        Catch failure As Exception When IsDatabaseFailure(failure) OrElse TypeOf failure Is ConfigurationErrorsException OrElse
                                        TypeOf failure Is ArgumentException
            Trace.TraceWarning("U02 Vendite multicanale: lettura 002 non riuscita.")
            Return Result(MarketplaceSalesOutcome.ReadFailed)
        Finally
            If db IsNot Nothing Then
                If Not clean Then
                    Try
                        MySqlConnection.ClearPool(db)
                    Catch cleanup As Exception When IsDatabaseFailure(cleanup)
                    End Try
                End If
                db.Dispose()
            End If
        End Try
    End Function

    Private Shared Function OfferWriteConnection(ByVal identity As OrderStorefrontIdentity, ByVal enabledSetting As String,
                                                 ByVal connectionName As String) As String
        If Not Same(Setting("Enabled"), "true") OrElse Not Same(Setting(enabledSetting), "true") OrElse
           Not Same(Setting("Environment"), "lab") OrElse Not Same(Setting("Contract"), SupportedContract) OrElse
           Not Same(Setting("Market"), "IT") OrElse Not Same(Setting("DatabaseScope"), identity.DatabaseScopeKey) OrElse
           Not Same(StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), identity.DatabaseScopeKey) Then Return String.Empty

        Try
            Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings(connectionName)
            If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return String.Empty
            Dim builder As New MySqlConnectionStringBuilder(settings.ConnectionString)
            Dim server As IPAddress = Nothing
            If Not IPAddress.TryParse(builder.Server, server) OrElse Not IPAddress.IsLoopback(server) OrElse
               builder.SslMode < MySqlSslMode.VerifyCA OrElse String.IsNullOrWhiteSpace(builder.UserID) OrElse
               Not Same(StorefrontSeoTenantContext.BuildDatabaseScopeKey(builder.ConnectionString), identity.DatabaseScopeKey) Then
                Return String.Empty
            End If
            Return builder.ConnectionString
        Catch failure As Exception When TypeOf failure Is ConfigurationErrorsException OrElse TypeOf failure Is ArgumentException
            Return String.Empty
        End Try
    End Function

    ' La pagina passa la riga della rilettura autorizzata. La procedura ricontrolla i permessi con l'UPDATE.
    Public Shared Function ConfirmOffer(ByVal identity As OrderStorefrontIdentity, ByVal accountId As Integer,
                                        ByVal offerId As Long, ByVal revision As Long, ByVal articleId As Integer,
                                        ByVal variantId As Integer) As MarketplaceOfferWriteOutcome
        Dim connection As String = OfferWriteConnection(identity, "MatchEnabled", "MarketplaceMatchConnectionString")
        If connection.Length = 0 Then Return MarketplaceOfferWriteOutcome.Unavailable

        Const sql As String = "CALL mh_confirm_offer(@company,@account,@market,@login,@user,@offer,@revision,@article,@variant)"
        Try
            Using db As New MySqlConnection(connection)
                db.Open()
                Using command As New MySqlCommand(sql, db)
                    AddIdentityParameters(command, identity)
                    command.Parameters.Add("@account", MySqlDbType.Int32).Value = accountId
                    command.Parameters.Add("@market", MySqlDbType.VarBinary, MarketItaly.Length).Value = MarketItaly
                    command.Parameters.Add("@offer", MySqlDbType.Int64).Value = offerId
                    command.Parameters.Add("@revision", MySqlDbType.Int64).Value = revision
                    command.Parameters.Add("@article", MySqlDbType.Int32).Value = articleId
                    command.Parameters.Add("@variant", MySqlDbType.Int32).Value = variantId
                    If Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1 Then
                        Return MarketplaceOfferWriteOutcome.Applied
                    End If
                End Using
            End Using
            Return MarketplaceOfferWriteOutcome.Rejected
        Catch failure As Exception When IsDatabaseFailure(failure) OrElse TypeOf failure Is ConfigurationErrorsException OrElse
                                        TypeOf failure Is ArgumentException
            Trace.TraceWarning("U02 Vendite multicanale: esito conferma abbinamento non disponibile.")
            Return MarketplaceOfferWriteOutcome.Unavailable
        End Try
    End Function

    Public Shared Function ReadPublicationPolicy(ByVal identity As OrderStorefrontIdentity, ByVal accountId As Integer,
                                                  ByVal offerId As Long) As DataRow
        Try
            Dim connection As String = SalesConnection("lab")
            If connection.Length = 0 OrElse Not Same(StorefrontSeoTenantContext.BuildDatabaseScopeKey(connection), identity.DatabaseScopeKey) Then Return Nothing
            Using db As New MySqlConnection(connection)
                db.Open()
                If Not PublicationContractApplied(db, PublicationReadProcedure) Then Return Nothing
                Dim rows As DataTable = ReadPublication(db, identity, "lab", accountId, offerId)
                Return If(rows.Rows.Count = 1, rows.Rows(0), Nothing)
            End Using
        Catch failure As Exception When IsDatabaseFailure(failure) OrElse TypeOf failure Is ConfigurationErrorsException OrElse
                                        TypeOf failure Is ArgumentException
            Trace.TraceWarning("U02 Vendite multicanale: lettura impostazioni invio non disponibile.")
            Return Nothing
        End Try
    End Function

    Public Shared Function SetOfferPublication(ByVal identity As OrderStorefrontIdentity, ByVal accountId As Integer,
                                               ByVal offerId As Long, ByVal mappingRevision As Long, ByVal policyRevision As Long,
                                               ByVal resource As String, ByVal enabled As Boolean) As MarketplaceOfferWriteOutcome
        Dim connection As String = OfferWriteConnection(identity, "PublishEnabled", "MarketplacePublishConnectionString")
        If connection.Length = 0 Then Return MarketplaceOfferWriteOutcome.Unavailable

        Const sql As String = "CALL mh_set_offer_publication(@company,@account,@market,@login,@user,@environment," &
            "@offer,@mapping_revision,@policy_revision,@resource,@enabled)"
        Try
            Using db As New MySqlConnection(connection)
                db.Open()
                If Not PublicationContractApplied(db, PublicationWriteProcedure) Then Return MarketplaceOfferWriteOutcome.Unavailable
                Using command As New MySqlCommand(sql, db)
                    AddPublicationParameters(command, identity, "lab", accountId, offerId)
                    command.Parameters.Add("@mapping_revision", MySqlDbType.Int64).Value = mappingRevision
                    command.Parameters.Add("@policy_revision", MySqlDbType.Int64).Value = policyRevision
                    command.Parameters.Add("@resource", MySqlDbType.VarBinary, 5).Value = Encoding.ASCII.GetBytes(resource)
                    command.Parameters.Add("@enabled", MySqlDbType.Byte).Value = If(enabled, 1, 0)
                    Return If(Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1,
                              MarketplaceOfferWriteOutcome.Applied, MarketplaceOfferWriteOutcome.Rejected)
                End Using
            End Using
        Catch failure As Exception When IsDatabaseFailure(failure) OrElse TypeOf failure Is ConfigurationErrorsException OrElse
                                        TypeOf failure Is ArgumentException
            Trace.TraceWarning("U02 Vendite multicanale: esito modifica invio non disponibile.")
            Return MarketplaceOfferWriteOutcome.Unavailable
        End Try
    End Function

    Private Shared Function PublicationContractApplied(ByVal db As MySqlConnection, ByVal procedureName As String) As Boolean
        Const sql As String = "SELECT ROUTINE_COMMENT FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA=DATABASE() " &
            "AND ROUTINE_TYPE='PROCEDURE' AND ROUTINE_NAME=@procedure"
        Using command As New MySqlCommand(sql, db)
            command.Parameters.Add("@procedure", MySqlDbType.VarChar, 64).Value = procedureName
            Return Same(TextValue(command.ExecuteScalar()), PublicationMarker)
        End Using
    End Function

    Private Shared Sub AddIdentityParameters(ByVal command As MySqlCommand, ByVal identity As OrderStorefrontIdentity)
        command.Parameters.Add("@company", MySqlDbType.Int32).Value = identity.CompanyId
        command.Parameters.Add("@login", MySqlDbType.Int32).Value = CInt(identity.LoginId)
        command.Parameters.Add("@user", MySqlDbType.Int32).Value = CInt(identity.UtentiId)
    End Sub

    Private Shared Sub AddPublicationParameters(ByVal command As MySqlCommand, ByVal identity As OrderStorefrontIdentity,
                                                ByVal targetEnvironment As String, ByVal accountId As Integer, ByVal offerId As Long)
        AddIdentityParameters(command, identity)
        command.Parameters.Add("@account", MySqlDbType.Int32).Value = accountId
        command.Parameters.Add("@market", MySqlDbType.VarBinary, MarketItaly.Length).Value = MarketItaly
        command.Parameters.Add("@environment", MySqlDbType.VarChar, 12).Value = targetEnvironment
        command.Parameters.Add("@offer", MySqlDbType.Int64).Value = If(offerId > 0, CObj(offerId), DBNull.Value)
    End Sub

    Private Shared Function ReadPublication(ByVal db As MySqlConnection, ByVal identity As OrderStorefrontIdentity,
                                            ByVal targetEnvironment As String, ByVal accountId As Integer, ByVal offerId As Long) As DataTable
        Const sql As String = "CALL mh_read_offer_publication(@company,@market,@login,@user,@environment,@account,@offer)"
        Using command As New MySqlCommand(sql, db)
            AddPublicationParameters(command, identity, targetEnvironment, accountId, offerId)
            Return ReadRows(command)
        End Using
    End Function

    Private Shared Function SalesConnection(ByVal targetEnvironment As String) As String
        Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("MarketplaceSalesConnectionString")
        Dim value As String = If(settings Is Nothing, String.Empty, settings.ConnectionString)
        If Not Same(targetEnvironment, "lab") Then Return value

        ' In IIS LAB riusa il provider KeepStore protetto, sul solo MySQL di loopback.
        If String.IsNullOrWhiteSpace(value) Then
            Dim native As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
            If native Is Nothing OrElse String.IsNullOrWhiteSpace(native.ConnectionString) Then Return String.Empty
            value = native.ConnectionString
        End If
        Dim builder As New MySqlConnectionStringBuilder(value)
        Dim server As IPAddress = Nothing
        If Not IPAddress.TryParse(builder.Server, server) OrElse Not IPAddress.IsLoopback(server) OrElse
           builder.SslMode < MySqlSslMode.VerifyCA Then Return String.Empty
        Return value
    End Function

    Private Shared Function ContractApplied(ByVal db As MySqlConnection) As Boolean
        Const sql As String =
            "SELECT COUNT(*) FROM mh_schema_release WHERE ObjectName='manifest' AND VersionNumber=1 " &
            "AND Phase='active' AND ScriptHash=@digest AND EXISTS (" &
            "SELECT 1 FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA=DATABASE() " &
            "AND ROUTINE_TYPE='PROCEDURE' AND ROUTINE_NAME='mh_read_order_fulfillment_004' AND ROUTINE_COMMENT=@marker)"
        Using command As New MySqlCommand(sql, db)
            command.Parameters.Add("@digest", MySqlDbType.VarChar, 64).Value = SchemaDigest
            command.Parameters.Add("@marker", MySqlDbType.VarChar, 100).Value = FulfillmentMarker
            Return Convert.ToInt32(command.ExecuteScalar(), CultureInfo.InvariantCulture) = 1
        End Using
    End Function

    Private Shared Function ReadSnapshot(ByVal db As MySqlConnection, ByVal identity As OrderStorefrontIdentity,
                                         ByVal targetEnvironment As String, ByVal matchEnabled As Boolean,
                                         ByVal publicationEnabled As Boolean) As MarketplaceSalesSummary
        Dim accounts As DataTable = CallRows(db, "CALL mh_list_accounts(@company,@login,@user)", identity)
        Dim authorized As Integer = 0
        Dim offerCounts As New Dictionary(Of String, Integer)(StringComparer.Ordinal)
        Dim summary As New MarketplaceSalesSummary With {
            .Outcome = MarketplaceSalesOutcome.Ready,
            .Orders = Columns("Channel", "AccountId", "ExternalOrderId", "DocumentNumber", "Total", "Currency", "Status", "Residual"),
            .Stocks = Columns("Channel", "AccountId", "SellerSku", "RemoteSku", "Desired", "Observed",
                              "Revision", "ObservedAt", "StockStatus"),
            .LinkedOffers = Columns("ChannelName", "AccountId", "ListingKey", "SellerSku", "Asin",
                                    "RemoteVariant", "ArticleId", "LocalVariant", "MatchStatus")}
        summary.Orders.Columns.Add("Deliveries", GetType(DataTable))
        summary.Orders.Columns.Add("DeliveryWithheld", GetType(Boolean))
        summary.LinkedOffers.Columns.Add("OfferId", GetType(Long))
        summary.LinkedOffers.Columns.Add("MatchRevision", GetType(Long))
        summary.LinkedOffers.Columns.Add("MatchArticle", GetType(Integer))
        summary.LinkedOffers.Columns.Add("MatchVariant", GetType(Integer))
        summary.LinkedOffers.Columns.Add("CanConfirm", GetType(Boolean))
        summary.LinkedOffers.Columns.Add("SyncPrice", GetType(Boolean))
        summary.LinkedOffers.Columns.Add("SyncStock", GetType(Boolean))
        summary.LinkedOffers.Columns.Add("CanPublishPrice", GetType(Boolean))
        summary.LinkedOffers.Columns.Add("CanPublishStock", GetType(Boolean))
        For Each account As DataRow In accounts.Rows
            If Not Same(TextValue(account("EnvironmentCode")), targetEnvironment) Then Continue For
            authorized += 1
            If authorized > MaxAccounts Then Return Result(MarketplaceSalesOutcome.ReadFailed)
        Next
        If authorized = 0 Then Return Result(MarketplaceSalesOutcome.NotGranted)

        Dim publicationRights As New Dictionary(Of Integer, DataRow)()
        If publicationEnabled Then
            For Each grant As DataRow In ReadPublication(db, identity, targetEnvironment, 0, 0).Rows
                publicationRights.Add(Convert.ToInt32(grant("AccountId"), CultureInfo.InvariantCulture), grant)
            Next
        End If
        For Each account As DataRow In accounts.Rows
            If Not Same(TextValue(account("EnvironmentCode")), targetEnvironment) Then Continue For
            Dim accountId As Integer = Convert.ToInt32(account("AccountId"), CultureInfo.InvariantCulture)
            Dim channel As String = TextValue(account("ChannelCode")).ToUpperInvariant()
            Dim id As String = accountId.ToString(CultureInfo.InvariantCulture)
            If summary.Orders.Rows.Count < RowLimit Then
                Dim orders As DataTable = CallRows(db,
                    "CALL mh_read_orders(@company,@account,@market,@login,@user,NULL,0)", identity, accountId)
                Dim details As Dictionary(Of Long, OrderFulfillment) = If(orders.Rows.Count = 0, Nothing,
                                                                         ReadFulfillment(db, identity, accountId))
                For Each order As DataRow In orders.Rows
                    If summary.Orders.Rows.Count = RowLimit Then Exit For
                    Dim detail As OrderFulfillment = Nothing
                    If Not details.TryGetValue(Convert.ToInt64(order("Id"), CultureInfo.InvariantCulture), detail) Then
                        detail = New OrderFulfillment()
                    End If
                    summary.Orders.Rows.Add(channel, id, TextValue(order("ExternalOrderId")),
                                            TextValue(order("NumeroDocumento")),
                                            Convert.ToDecimal(order("Total"), CultureInfo.InvariantCulture).ToString("0.00", CultureInfo.CurrentCulture),
                                            TextValue(order("Currency")), TextValue(order("RemoteStatus")),
                                            detail.Residual, detail.Deliveries, detail.Withheld)
                Next
            End If

            Dim includeStocks As Boolean = summary.Stocks.Rows.Count < RowLimit
            Dim offerChannelName As String = Nothing
            Dim shownOffers As Integer = 0
            Dim includeOffers As Boolean = OfferChannelNames.TryGetValue(channel, offerChannelName)
            If includeOffers Then
                offerCounts.TryGetValue(channel, shownOffers)
                includeOffers = shownOffers < RowLimit
            End If
            If Not includeStocks AndAlso Not includeOffers Then Continue For

            Dim canMatchAccount As Boolean = matchEnabled AndAlso Convert.ToBoolean(account("CanMatch"), CultureInfo.InvariantCulture)
            Dim publicationGrant As DataRow = Nothing
            publicationRights.TryGetValue(accountId, publicationGrant)
            For Each offer As DataRow In CallRows(db,
                "CALL mh_read_offers(@company,@account,@market,@login,@user,NULL,0)", identity, accountId).Rows
                Dim remoteVariant As String = TextValue(offer("VariantKey"))
                If includeStocks AndAlso summary.Stocks.Rows.Count < RowLimit Then
                    summary.Stocks.Rows.Add(channel, id, TextValue(offer("SellerSku")), remoteVariant,
                                            DisplayValue(offer("DesiredQuantity")), DisplayValue(offer("ObservedQuantity")),
                                            TextValue(offer("Revision")), DisplayValue(offer("ObservedUtc")),
                                            StockStatus(TextValue(offer("StockState"))))
                End If
                If includeOffers AndAlso shownOffers < RowLimit Then
                    Dim asin As String = If(Same(channel, "AMAZON"), TextValue(offer("ExternalCatalogId")), String.Empty)
                    Dim localVariant As String = DisplayValue(offer("TCid"))
                    Dim state As String = TextValue(offer("State"))
                    Dim sellable As Boolean = Not Convert.ToBoolean(offer("IsParent"), CultureInfo.InvariantCulture)
                    Dim canConfirm As Boolean = sellable AndAlso canMatchAccount AndAlso (state = "candidate" OrElse state = "confirmed")
                    Dim mayPublish As Boolean = sellable AndAlso state = "confirmed" AndAlso publicationGrant IsNot Nothing
                    summary.LinkedOffers.Rows.Add(offerChannelName, id, TextValue(offer("ListingKey")), DisplayValue(offer("SellerSku")),
                                                 If(asin.Length = 0, "—", asin),
                                                 If(remoteVariant.Length = 0, "—", remoteVariant), DisplayValue(offer("ArticoliId")),
                                                 If(localVariant = "-1", "Senza variante", localVariant),
                                                 OfferMatchStatus(state), offer("Id"), offer("Revision"), offer("ArticoliId"),
                                                 offer("TCid"), canConfirm,
                                                 Convert.ToBoolean(offer("SyncPrice"), CultureInfo.InvariantCulture),
                                                 Convert.ToBoolean(offer("SyncStock"), CultureInfo.InvariantCulture),
                                                 mayPublish AndAlso Convert.ToBoolean(publicationGrant("CanPublishPrice"), CultureInfo.InvariantCulture),
                                                 mayPublish AndAlso Convert.ToBoolean(publicationGrant("CanPublishStock"), CultureInfo.InvariantCulture))
                    shownOffers += 1
                End If
            Next
            If includeOffers Then offerCounts(channel) = shownOffers
        Next

        summary.OrdersAtLimit = summary.Orders.Rows.Count = RowLimit
        summary.StocksAtLimit = summary.Stocks.Rows.Count = RowLimit
        summary.LinkedOffersAtLimit = offerCounts.ContainsValue(RowLimit)
        Return summary
    End Function

    Private NotInheritable Class OrderFulfillment
        Public Property Residual As String = "—"
        Public Property Withheld As Boolean
        Public ReadOnly Deliveries As DataTable = Columns("Document", "Tracking")
    End Class

    Private Shared Function ReadFulfillment(ByVal db As MySqlConnection, ByVal identity As OrderStorefrontIdentity,
                                            ByVal accountId As Integer) As Dictionary(Of Long, OrderFulfillment)
        Dim byOrder As New Dictionary(Of Long, OrderFulfillment)()
        Dim result As DataTable = CallRows(db,
            "CALL mh_read_order_fulfillment_004(@company,@account,@market,@login,@user,NULL,0)", identity, accountId)
        For Each row As DataRow In result.Rows
            Dim orderId As Long = Convert.ToInt64(row("OrderId"), CultureInfo.InvariantCulture)
            Dim detail As OrderFulfillment = Nothing
            If Not byOrder.TryGetValue(orderId, detail) Then
                detail = New OrderFulfillment With {.Withheld = Convert.ToBoolean(row("DeliveryWithheld"), CultureInfo.InvariantCulture)}
                If Not row.IsNull("Residual") Then
                    detail.Residual = Convert.ToDecimal(row("Residual"), CultureInfo.InvariantCulture).
                        ToString("0.#####", CultureInfo.CurrentCulture)
                End If
                byOrder.Add(orderId, detail)
            End If
            If row.IsNull("DeliveryId") Then Continue For

            Dim caption As String = TextValue(row("DeliveryType")) & " " & TextValue(row("DeliveryNumber"))
            If Not row.IsNull("DeliveryBis") AndAlso Convert.ToBoolean(row("DeliveryBis"), CultureInfo.InvariantCulture) Then
                caption &= " bis"
            End If
            If Not row.IsNull("DeliveryDate") Then
                caption &= " del " & Convert.ToDateTime(row("DeliveryDate"), CultureInfo.InvariantCulture).
                    ToString("dd/MM/yyyy", CultureInfo.InvariantCulture)
            End If
            detail.Deliveries.Rows.Add(caption, DisplayValue(row("Tracking")))
        Next
        Return byOrder
    End Function

    Private Shared Function CallRows(ByVal db As MySqlConnection, ByVal sql As String,
                                     ByVal identity As OrderStorefrontIdentity, Optional ByVal accountId As Integer = 0) As DataTable
        Using command As New MySqlCommand(sql, db)
            AddIdentityParameters(command, identity)
            If accountId > 0 Then
                command.Parameters.Add("@account", MySqlDbType.Int32).Value = accountId
                command.Parameters.Add("@market", MySqlDbType.VarBinary, MarketItaly.Length).Value = MarketItaly
            End If
            Return ReadRows(command)
        End Using
    End Function

    Private Shared Function ReadRows(ByVal command As MySqlCommand) As DataTable
        Using reader As MySqlDataReader = command.ExecuteReader()
            Dim table As New DataTable()
            table.Locale = CultureInfo.InvariantCulture
            ' Le righe di evasione di uno stesso ordine devono restare distinte.
            For index As Integer = 0 To reader.FieldCount - 1
                table.Columns.Add(reader.GetName(index), GetType(Object))
            Next
            While reader.Read()
                Dim values(reader.FieldCount - 1) As Object
                reader.GetValues(values)
                table.Rows.Add(values)
            End While
            Return table
        End Using
    End Function

    Private Shared Function Columns(ParamArray names As String()) As DataTable
        Dim table As New DataTable()
        table.Locale = CultureInfo.InvariantCulture
        For Each name As String In names
            table.Columns.Add(name, GetType(String))
        Next
        Return table
    End Function

    Private Shared Function TextValue(ByVal value As Object) As String
        Dim octets As Byte() = TryCast(value, Byte())
        If octets IsNot Nothing Then Return Encoding.UTF8.GetString(octets)
        Return Convert.ToString(value, CultureInfo.InvariantCulture)
    End Function

    Private Shared Function DisplayValue(ByVal value As Object) As String
        If value Is DBNull.Value Then Return "—"
        If TypeOf value Is DateTime Then Return CDate(value).ToString("dd/MM/yyyy HH:mm:ss", CultureInfo.InvariantCulture)
        Return TextValue(value)
    End Function

    Private Shared Function StockStatus(ByVal state As String) As String
        Select Case state
            Case "confirmed" : Return "Allineata"
            Case "mismatch" : Return "Scostamento"
            Case "uncertain" : Return "Da riconciliare"
            Case "rejected" : Return "Rifiutata"
            Case "pending" : Return "In attesa"
            Case Else : Return "Da rilevare"
        End Select
    End Function

    Private Shared Function OfferMatchStatus(ByVal state As String) As String
        Select Case state
            Case "candidate" : Return "Da associare"
            Case "confirmed" : Return "Associata"
            Case "revoked" : Return "Revocata"
            Case Else : Return "Da verificare"
        End Select
    End Function

    Private Shared Sub Execute(ByVal db As MySqlConnection, ByVal sql As String)
        Using command As New MySqlCommand(sql, db)
            command.ExecuteNonQuery()
        End Using
    End Sub

    Private Shared Function IsDatabaseFailure(ByVal failure As Exception) As Boolean
        Return TypeOf failure Is System.Data.Common.DbException OrElse TypeOf failure Is TimeoutException OrElse
               TypeOf failure Is System.IO.IOException OrElse TypeOf failure Is System.Net.Sockets.SocketException
    End Function

    Private Shared Function Setting(ByVal name As String) As String
        Return ConfigurationManager.AppSettings(SettingPrefix & name)
    End Function

    Private Shared Function Same(ByVal actual As String, ByVal expected As String) As Boolean
        Return String.Equals(actual, expected, StringComparison.Ordinal)
    End Function

    Private Shared Function Result(ByVal outcome As MarketplaceSalesOutcome) As MarketplaceSalesSummary
        Return New MarketplaceSalesSummary With {.Outcome = outcome}
    End Function
End Class
