Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Concurrent
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Threading
Imports MySql.Data.MySqlClient

' SITE-CONTROL-PANEL-1A. Impostazioni del sito scelte dal gestionale, tabella aziende_ecommerce (script in docs/PANNELLO_SITO_DB_SCRIPTS.md).
' Oggi una sola: ColoreAccento, il colore del negozio. Lettura SEPARATA e facoltativa: senza la tabella, senza la colonna o senza valore il sito resta com'era.
' In memoria per database configurato, 2 minuti; alla scadenza legge UNA richiesta per volta, le altre usano intanto il valore che c'e.
' Errore passeggero: vale l'ultima lettura buona per 15 minuti al massimo e si riprova dopo 60 secondi. Tabella o colonna assente: nessun valore, subito.
Public NotInheritable Class KeepStoreSiteSettings
    Private Shared ReadOnly Fresh As TimeSpan = TimeSpan.FromMinutes(2)
    Private Shared ReadOnly RetryAfterError As TimeSpan = TimeSpan.FromSeconds(60)
    Private Shared ReadOnly KeepLastGood As TimeSpan = TimeSpan.FromMinutes(15)
    Private Const FirstReadWaitMilliseconds As Integer = 3000
    Private Shared ReadOnly Scopes As New ConcurrentDictionary(Of String, ScopeState)(StringComparer.Ordinal)

    Private NotInheritable Class ScopeState
        Public ReadOnly Gate As New Object()
        Public Current As Snapshot
    End Class

    Private NotInheritable Class Snapshot
        Public ReadOnly Values As Dictionary(Of Integer, String)
        Public ReadOnly GoodUtc As DateTime
        Public ReadOnly NextUtc As DateTime

        Public Sub New(ByVal values As Dictionary(Of Integer, String), ByVal goodUtc As DateTime, ByVal nextUtc As DateTime)
            Me.Values = values
            Me.GoodUtc = goodUtc
            Me.NextUtc = nextUtc
        End Sub
    End Class

    Private Sub New()
    End Sub

    ' Il testo salvato per l'azienda, oppure vuoto; la forma del colore la controlla chi lo usa. Non solleva mai errori.
    Public Shared Function AccentColorForCompany(ByVal companyId As Integer) As String
        Try
            Return ValueFor(StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId, AddressOf ReadAccentColors, DateTime.UtcNow)
        Catch
            Return String.Empty
        End Try
    End Function

    Friend Shared Function ValueFor(ByVal scopeKey As String, ByVal companyId As Integer, ByVal reader As Func(Of Dictionary(Of Integer, String)), ByVal nowUtc As DateTime) As String
        If companyId <= 0 OrElse String.IsNullOrEmpty(scopeKey) Then Return String.Empty
        Dim state As ScopeState = Scopes.GetOrAdd(scopeKey, Function(key) New ScopeState())
        Dim snapshot As Snapshot = Volatile.Read(state.Current)
        If snapshot Is Nothing OrElse nowUtc >= snapshot.NextUtc Then
            Dim taken As Boolean = False
            Try
                Monitor.TryEnter(state.Gate, If(snapshot Is Nothing, FirstReadWaitMilliseconds, 0), taken)
                If taken Then
                    Dim current As Snapshot = Volatile.Read(state.Current)
                    If current Is Nothing OrElse nowUtc >= current.NextUtc Then Volatile.Write(state.Current, Reload(current, reader, nowUtc))
                End If
            Finally
                If taken Then Monitor.Exit(state.Gate)
            End Try
            snapshot = Volatile.Read(state.Current)
        End If
        Dim value As String = Nothing
        If snapshot IsNot Nothing AndAlso snapshot.Values.TryGetValue(companyId, value) AndAlso value IsNot Nothing Then Return value
        Return String.Empty
    End Function

    Private Shared Function Reload(ByVal previous As Snapshot, ByVal reader As Func(Of Dictionary(Of Integer, String)), ByVal nowUtc As DateTime) As Snapshot
        Try
            Return New Snapshot(reader(), nowUtc, nowUtc.Add(Fresh))
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            ' colonna o tabella assente: non e un guasto, e un database non ancora allineato
            Return New Snapshot(New Dictionary(Of Integer, String)(), nowUtc, nowUtc.Add(Fresh))
        Catch
            If previous IsNot Nothing AndAlso nowUtc - previous.GoodUtc <= KeepLastGood Then Return New Snapshot(previous.Values, previous.GoodUtc, nowUtc.Add(RetryAfterError))
            Return New Snapshot(New Dictionary(Of Integer, String)(), DateTime.MinValue, nowUtc.Add(RetryAfterError))
        End Try
    End Function

    Private Shared Function ReadAccentColors() As Dictionary(Of Integer, String)
        Dim values As New Dictionary(Of Integer, String)()
        Using connection As New MySqlConnection(System.Configuration.ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            Using command As New MySqlCommand("SELECT AziendeId, ColoreAccento FROM aziende_ecommerce WHERE ColoreAccento IS NOT NULL", connection)
                command.CommandTimeout = 5
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        values(Convert.ToInt32(reader("AziendeId"), CultureInfo.InvariantCulture)) = Convert.ToString(reader("ColoreAccento"), CultureInfo.InvariantCulture)
                    End While
                End Using
            End Using
        End Using
        Return values
    End Function
End Class
