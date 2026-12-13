Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Collections.ObjectModel
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

' SOCIAL-CHANNELS-2A. Lettura dei profili social del piede (tabella social_buttons, maschera "Canali social" del gestionale); regole in KeepStoreFooterSocialPolicy.
' - L'azienda la sceglie il chiamante dall'identita dell'host; qui arriva solo il suo id, usato anche nella query.
' - Cache breve per database E azienda (StorefrontTenantScopedCache, area propria): mai una voce condivisa fra aziende.
' - Sola lettura. enabled e show_footer sono tinyint(1): il connettore li leggerebbe come Boolean, quindi si convertono con CAST.
' - Tabella (1146) o colonne nuove (1054) assenti, cioe database non ancora allineato = "nessun profilo", esito valido che si memorizza;
'   ogni altro errore non si memorizza e il piede resta senza profili.
Public NotInheritable Class KeepStoreFooterSocial
    Private Const CacheArea As String = "FooterSocial"
    Private Const CacheSeconds As Integer = 600

    Public Const RowsSql As String =
        "SELECT id AS RowId, `key` AS ChannelKey, `value` AS ChannelValue, CAST(enabled AS SIGNED) AS ChannelEnabled, " &
        "CAST(show_footer AS SIGNED) AS ChannelFooter, button_order AS ChannelOrder FROM social_buttons WHERE company_id=@companyId ORDER BY button_order, id"

    Private Shared ReadOnly NoLinks As IList(Of KeepStoreFooterSocialLink) = New ReadOnlyCollection(Of KeepStoreFooterSocialLink)(New List(Of KeepStoreFooterSocialLink)())

    Private Sub New()
    End Sub

    ' Mai Nothing: senza azienda, senza dati o con un errore il risultato e la lista vuota. La lista restituita non si puo modificare (e quella in cache).
    Public Shared Function ForCompany(ByVal companyId As Integer) As IList(Of KeepStoreFooterSocialLink)
        If companyId <= 0 Then Return NoLinks
        Dim links As ReadOnlyCollection(Of KeepStoreFooterSocialLink) = StorefrontTenantScopedCache.GetOrLoad(Of ReadOnlyCollection(Of KeepStoreFooterSocialLink))(CacheArea, StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId, String.Empty, CacheSeconds,
            Function() LoadLinks(companyId))
        If links Is Nothing Then Return NoLinks
        Return links
    End Function

    Private Shared Function LoadLinks(ByVal companyId As Integer) As ReadOnlyCollection(Of KeepStoreFooterSocialLink)
        Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
        If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return Nothing
        Using connection As New MySqlConnection(settings.ConnectionString)
            connection.Open()
            Return ReadLinks(connection, companyId)
        End Using
    End Function

    ' Lettura su una connessione gia aperta (usata anche dalla prova sul LAB).
    Public Shared Function ReadLinks(ByVal connection As MySqlConnection, ByVal companyId As Integer) As ReadOnlyCollection(Of KeepStoreFooterSocialLink)
        Dim rows As New List(Of KeepStoreFooterSocialRow)()
        Try
            Using command As New MySqlCommand(RowsSql, connection)
                command.CommandType = CommandType.Text
                command.CommandTimeout = 3
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        rows.Add(New KeepStoreFooterSocialRow(IntOf(reader, "RowId"), TextOf(reader, "ChannelKey"), TextOf(reader, "ChannelValue"),
                                                              IntOf(reader, "ChannelEnabled"), IntOf(reader, "ChannelFooter"), IntOf(reader, "ChannelOrder")))
                    End While
                End Using
            End Using
        Catch ex As MySqlException
            If IsMissingSchema(ex.Number) Then Return New ReadOnlyCollection(Of KeepStoreFooterSocialLink)(New List(Of KeepStoreFooterSocialLink)())
            Throw
        End Try
        Return New ReadOnlyCollection(Of KeepStoreFooterSocialLink)(New List(Of KeepStoreFooterSocialLink)(KeepStoreFooterSocialPolicy.SelectLinks(rows)))
    End Function

    ' 1146 = tabella assente, 1054 = colonna assente (database non ancora allineato): esito valido "nessun profilo".
    Public Shared Function IsMissingSchema(ByVal errorNumber As Integer) As Boolean
        Return errorNumber = 1146 OrElse errorNumber = 1054
    End Function

    Private Shared Function TextOf(ByVal reader As IDataRecord, ByVal name As String) As String
        Dim ordinal As Integer = reader.GetOrdinal(name)
        If reader.IsDBNull(ordinal) Then Return String.Empty
        Return Convert.ToString(reader.GetValue(ordinal), CultureInfo.InvariantCulture)
    End Function

    Private Shared Function IntOf(ByVal reader As IDataRecord, ByVal name As String) As Integer
        Dim ordinal As Integer = reader.GetOrdinal(name)
        If reader.IsDBNull(ordinal) Then Return 0
        Return Convert.ToInt32(reader.GetValue(ordinal), CultureInfo.InvariantCulture)
    End Function
End Class
