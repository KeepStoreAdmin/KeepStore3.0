Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

' SOCIAL-CHANNELS-2B. Canali di contatto dell'azienda (pulsante fisso del sito e scheda articolo) dalla maschera "Canali social" del gestionale.
' - L'azienda la sceglie il chiamante dall'identita dell'host; qui arriva solo il suo id.
' - Cache breve per database E azienda (StorefrontTenantScopedCache): mai una voce condivisa fra aziende.
' - Sola lettura, ogni tinyint(1) convertito con CAST (il connettore lo leggerebbe come Boolean).
' - Tabella assente (1146) = nessun canale; colonne nuove assenti (1054, database non ancora allineato) = la lettura di oggi
'   (KeepStoreContactChannels, solo WhatsApp); ogni altro errore non si memorizza.
Public NotInheritable Class KeepStoreContactWidget
    Private Const CacheArea As String = "ContactWidget"
    Private Const CacheSeconds As Integer = 600

    Public Const RowsSql As String =
        "SELECT b.id AS Id, b.`key` AS ChannelKey, b.`value` AS ChannelValue, CAST(COALESCE(b.show_widget,0) AS SIGNED) AS ShowWidget, " &
        "CAST(COALESCE(b.show_product,0) AS SIGNED) AS ShowProduct, COALESCE(b.button_order,0) AS ButtonOrder, COALESCE(b.label_text,'') AS LabelText " &
        "FROM social_buttons b WHERE b.company_id=@companyId AND b.enabled=1"

    Public Const RulesSql As String =
        "SELECT CAST(COALESCE(r.enabled,0) AS SIGNED) AS Enabled, COALESCE(r.callToAction,'') AS CallToAction, COALESCE(r.buttonColor,'') AS ButtonColor, " &
        "COALESCE(r.position,'') AS Position, COALESCE(r.welcomeMessage,'') AS WelcomeMessage, COALESCE(r.openingHours,'') AS OpeningHours, " &
        "CAST(COALESCE(r.showOnMobile,1) AS SIGNED) AS ShowOnMobile, CAST(COALESCE(r.showOnDesktop,1) AS SIGNED) AS ShowOnDesktop " &
        "FROM social_buttons_rules r WHERE r.company_id=@companyId"

    Private Sub New()
    End Sub

    ' Mai Nothing: senza azienda, senza dati o con un errore il risultato e KeepStoreContactModel.None.
    Public Shared Function ForCompany(ByVal companyId As Integer) As KeepStoreContactModel
        If companyId <= 0 Then Return KeepStoreContactModel.None
        Dim model As KeepStoreContactModel = StorefrontTenantScopedCache.GetOrLoad(Of KeepStoreContactModel)(CacheArea, StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId, String.Empty, CacheSeconds,
            Function() LoadModel(companyId))
        If model Is Nothing Then Return KeepStoreContactModel.None
        Return model
    End Function

    Private Shared Function LoadModel(ByVal companyId As Integer) As KeepStoreContactModel
        Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
        If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return Nothing
        Using connection As New MySqlConnection(settings.ConnectionString)
            connection.Open()
            Return ReadModel(connection, companyId)
        End Using
    End Function

    ' Lettura su una connessione gia aperta (usata anche dalla prova sul LAB).
    Public Shared Function ReadModel(ByVal connection As MySqlConnection, ByVal companyId As Integer) As KeepStoreContactModel
        Dim rows As New List(Of KeepStoreContactRow)()
        Dim rules As New List(Of KeepStoreContactRules)()
        Try
            Using command As New MySqlCommand(RowsSql, connection)
                command.CommandType = CommandType.Text
                command.CommandTimeout = 3
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        rows.Add(New KeepStoreContactRow(IntOf(reader, "Id"), TextOf(reader, "ChannelKey"), TextOf(reader, "ChannelValue"), IntOf(reader, "ShowWidget"),
                                                         IntOf(reader, "ShowProduct"), IntOf(reader, "ButtonOrder"), TextOf(reader, "LabelText")))
                    End While
                End Using
            End Using
            Using command As New MySqlCommand(RulesSql, connection)
                command.CommandType = CommandType.Text
                command.CommandTimeout = 3
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        rules.Add(New KeepStoreContactRules(IntOf(reader, "Enabled"), TextOf(reader, "CallToAction"), TextOf(reader, "ButtonColor"), TextOf(reader, "Position"),
                                                            TextOf(reader, "WelcomeMessage"), TextOf(reader, "OpeningHours"), IntOf(reader, "ShowOnMobile"), IntOf(reader, "ShowOnDesktop")))
                    End While
                End Using
            End Using
        Catch ex As MySqlException
            If ex.Number = 1146 Then Return KeepStoreContactModel.None
            If ex.Number = 1054 Then Return KeepStoreContactWidgetPolicy.FromLegacy(KeepStoreContactChannels.ReadChannel(connection, companyId))
            Throw
        End Try
        ' Piu di una regola per la stessa azienda: nessuna e certa, quindi pulsante spento (la scheda non dipende dalla regola).
        Return KeepStoreContactWidgetPolicy.Build(rows, If(rules.Count = 1, rules(0), Nothing))
    End Function

    Private Shared Function TextOf(ByVal reader As IDataRecord, ByVal name As String) As String
        Dim ordinal As Integer = reader.GetOrdinal(name)
        If reader.IsDBNull(ordinal) Then Return String.Empty
        Return Convert.ToString(reader.GetValue(ordinal), CultureInfo.InvariantCulture)
    End Function

    Private Shared Function IntOf(ByVal reader As IDataRecord, ByVal name As String) As Integer
        Dim ordinal As Integer = reader.GetOrdinal(name)
        If reader.IsDBNull(ordinal) Then Return 0
        Dim value As Long
        If Not Long.TryParse(Convert.ToString(reader.GetValue(ordinal), CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, value) Then Return 0
        If value > Integer.MaxValue OrElse value < Integer.MinValue Then Return 0
        Return CInt(value)
    End Function
End Class
