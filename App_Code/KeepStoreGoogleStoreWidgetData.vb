Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Web
Imports MySql.Data.MySqlClient

' GCR-BADGE-1A. L'ID Merchant di Google per azienda (aziende.google_merchant_id) per il widget del negozio. Lettura SEPARATA e facoltativa, MAI dentro la query principale delle
' aziende (su un database senza la colonna l'elenco si svuoterebbe e tutto il sito risponderebbe 421). Cache per database configurato: 10 minuti; una lettura fallita vale
' "nessun ID" per soli 60 secondi. Un id che compare su piu righe (la chiave di aziende e (id, IvaTipo)) non da nessun ID.
Public NotInheritable Class KeepStoreGoogleStoreWidgetData
    Private Sub New()
    End Sub

    Private Const CachePrefix As String = "KeepStore:GoogleStoreWidget:MerchantIds:"

    Public Shared Function MerchantIdForCompany(ByVal companyId As Integer) As String
        If companyId <= 0 Then Return String.Empty
        Dim ids As Dictionary(Of Integer, String) = LoadIds()
        Dim value As String = Nothing
        If ids.TryGetValue(companyId, value) AndAlso Not String.IsNullOrEmpty(value) Then Return value
        Return String.Empty
    End Function

    Private Shared Function LoadIds() As Dictionary(Of Integer, String)
        Dim scope As String = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey()
        If String.IsNullOrEmpty(scope) Then Return New Dictionary(Of Integer, String)()
        Dim key As String = CachePrefix & scope
        Dim cached As Dictionary(Of Integer, String) = TryCast(HttpRuntime.Cache(key), Dictionary(Of Integer, String))
        If cached IsNot Nothing Then Return cached
        Try
            Dim rows As New List(Of KeyValuePair(Of Integer, String))()
            Using connection As New MySqlConnection(System.Configuration.ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT Id, IFNULL(google_merchant_id,'') AS gm FROM aziende ORDER BY Id", connection)
                    command.CommandTimeout = 5
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            rows.Add(New KeyValuePair(Of Integer, String)(Convert.ToInt32(reader("Id"), System.Globalization.CultureInfo.InvariantCulture), Convert.ToString(reader("gm"), System.Globalization.CultureInfo.InvariantCulture)))
                        End While
                    End Using
                End Using
            End Using
            Dim picked As Dictionary(Of Integer, String) = KeepStoreGoogleStoreWidget.PickMerchantIds(rows)
            HttpRuntime.Cache.Insert(key, picked, Nothing, DateTime.UtcNow.AddMinutes(10), System.Web.Caching.Cache.NoSlidingExpiration)
            Return picked
        Catch
            Dim empty As New Dictionary(Of Integer, String)()
            Try
                HttpRuntime.Cache.Insert(key, empty, Nothing, DateTime.UtcNow.AddSeconds(60), System.Web.Caching.Cache.NoSlidingExpiration)
            Catch
            End Try
            Return empty
        End Try
    End Function
End Class
