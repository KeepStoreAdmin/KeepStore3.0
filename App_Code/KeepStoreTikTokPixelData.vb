Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Web
Imports MySql.Data.MySqlClient

' TIKTOK-PIXEL-1A. Il codice del pixel di TikTok per azienda, dalla tabella aziende_tiktok_pixel (script in docs/TIKTOK_PIXEL_DB_SCRIPTS.md), NON da una colonna di aziende:
' il gestionale salva le aziende passando le colonne per posizione e una colonna nuova lo romperebbe. Lettura SEPARATA e facoltativa: su un database senza la tabella
' (non ancora allineato) la lettura fallisce e vale "nessun codice", il sito non si rompe. Solo aziende con un id su UNA sola riga di aziende (chiave (id, IvaTipo)), come Meta.
' Cache per database configurato: 10 minuti; una lettura fallita vale "nessun codice" per soli 60 secondi.
Public NotInheritable Class KeepStoreTikTokPixelData
    Private Sub New()
    End Sub

    Private Const CachePrefix As String = "KeepStore:TikTokPixel:PixelIds:"

    Public Shared Function PixelIdForCompany(ByVal companyId As Integer) As String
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
                Using command As New MySqlCommand("SELECT p.AziendeId, p.PixelId FROM aziende_tiktok_pixel p WHERE (SELECT COUNT(*) FROM aziende a WHERE a.id = p.AziendeId) = 1 ORDER BY p.AziendeId", connection)
                    command.CommandTimeout = 5
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            rows.Add(New KeyValuePair(Of Integer, String)(Convert.ToInt32(reader("AziendeId"), System.Globalization.CultureInfo.InvariantCulture), Convert.ToString(reader("PixelId"), System.Globalization.CultureInfo.InvariantCulture)))
                        End While
                    End Using
                End Using
            End Using
            Dim picked As Dictionary(Of Integer, String) = KeepStoreTikTokPixel.PickPixelIds(rows)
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
