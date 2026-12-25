Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Concurrent
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Threading
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-HIDDEN-PRICES-1A: prezzi visibili solo dopo l'accesso (aziende_ecommerce.PrezziSoloDopoAccesso, una scelta per azienda) e scritta da mostrare al loro posto.
' Unica fonte della regola: contesto dei prezzi, carrello, cataloghi, vetrina interna, dati per i motori e pixel chiedono qui.
' Tabella o colonna della scelta assente = prezzi visibili, come sempre. Colonna della sola scritta assente = scritta predefinita.
' Ogni altro errore: vale l'ultima lettura buona per 15 minuti; senza una lettura buona i prezzi restano nascosti e si riprova dopo pochi secondi.
Public NotInheritable Class KeepStorePriceVisibility
    Public Const DefaultText As String = "Accedi per vedere il prezzo"
    Public Const LoginActionText As String = "Accedi o registrati"

    Private Shared ReadOnly Fresh As TimeSpan = TimeSpan.FromMinutes(2)
    Private Shared ReadOnly RetryAfterError As TimeSpan = TimeSpan.FromSeconds(5)
    Private Shared ReadOnly KeepLastGood As TimeSpan = TimeSpan.FromMinutes(15)
    Private Const FirstReadWaitMilliseconds As Integer = 3000
    Private Shared ReadOnly Scopes As New ConcurrentDictionary(Of String, ScopeState)(StringComparer.Ordinal)

    Private NotInheritable Class ScopeState
        Public ReadOnly Gate As New Object()
        Public Current As Snapshot
    End Class

    Private NotInheritable Class Snapshot
        ' Aziende con i prezzi nascosti e la loro scritta; Nothing = la scelta non si e potuta leggere.
        Public ReadOnly Hidden As Dictionary(Of Integer, String)
        Public ReadOnly GoodUtc As DateTime
        Public ReadOnly NextUtc As DateTime

        Public Sub New(ByVal hidden As Dictionary(Of Integer, String), ByVal goodUtc As DateTime, ByVal nextUtc As DateTime)
            Me.Hidden = hidden
            Me.GoodUtc = goodUtc
            Me.NextUtc = nextUtc
        End Sub
    End Class

    Private Sub New()
    End Sub

    ' La scritta da mostrare al posto del prezzo se l'azienda lo nasconde a chi non e entrato; Nothing = prezzi visibili a tutti. Testo semplice: chi lo scrive in pagina lo codifica.
    ' Azienda non risolta (0): vale come nascosto se almeno un'azienda di questo database nasconde i prezzi.
    Public Shared Function HiddenText(ByVal companyId As Integer) As String
        Return TextFor(StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey(), companyId, AddressOf ReadHiddenCompanies, DateTime.UtcNow)
    End Function

    Public Shared Function HiddenForCompany(ByVal companyId As Integer) As Boolean
        Return HiddenText(companyId) IsNot Nothing
    End Function

    ' Vero se chi fa questa richiesta non deve ricevere prezzi: la scelta e attiva e non c'e un accesso valido per questa azienda.
    Public Shared Function HiddenForVisitor(ByVal context As HttpContext) As Boolean
        Dim companyId As Integer = 0
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(context)
        If tenant IsNot Nothing Then companyId = tenant.CompanyId
        If companyId > 0 AndAlso IsSignedIn(context, companyId) Then Return False
        Return HiddenForCompany(companyId)
    End Function

    ' Indirizzo dell'accesso con ritorno alla scheda dell'articolo (o alla pagina indicata), controllato dalla stessa regola usata dopo l'accesso.
    Public Shared Function LoginUrlForArticle(ByVal context As HttpContext, ByVal articleId As Integer, Optional ByVal tcId As Integer = -1) As String
        If articleId <= 0 Then Return PostLoginReturnUrlPolicy.BuildLoginUrl(context, "/articoli.aspx")
        Dim target As String = "/articolo.aspx?id=" & articleId.ToString(CultureInfo.InvariantCulture)
        If tcId > 0 Then target &= "&TCid=" & tcId.ToString(CultureInfo.InvariantCulture)
        Return PostLoginReturnUrlPolicy.BuildLoginUrl(context, target)
    End Function

    ' Per i cataloghi storici, legati a un dominio e non alla richiesta: confronto esatto con url1/url2; dominio di nessuna o di piu aziende = azienda non risolta.
    Public Shared Function HiddenForDomain(ByVal domain As String) As Boolean
        Dim host As String = StorefrontCanonicalHostPolicy.NormalizeHost(domain)
        Dim companyId As Integer = 0
        Dim matches As Integer = 0
        If Not String.IsNullOrEmpty(host) Then
            Using connection As New MySqlConnection(System.Configuration.ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                connection.Open()
                Using command As New MySqlCommand("SELECT Id, url1, url2 FROM aziende", connection)
                    command.CommandTimeout = 5
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            If StorefrontCanonicalHostPolicy.NormalizeHost(Convert.ToString(reader("url1"), CultureInfo.InvariantCulture)) = host OrElse
                               StorefrontCanonicalHostPolicy.NormalizeHost(Convert.ToString(reader("url2"), CultureInfo.InvariantCulture)) = host Then
                                matches += 1
                                companyId = Convert.ToInt32(reader("Id"), CultureInfo.InvariantCulture)
                            End If
                        End While
                    End Using
                End Using
            End Using
        End If
        Return HiddenForCompany(If(matches = 1, companyId, 0))
    End Function

    ' Risposta dei cataloghi storici fermi: nessun dato e nessun allegato.
    Public Shared Sub WriteCatalogUnavailable(ByVal response As HttpResponse)
        response.Clear()
        response.ClearHeaders()
        response.StatusCode = 404
        response.TrySkipIisCustomErrors = True
        response.Cache.SetCacheability(HttpCacheability.NoCache)
        response.Cache.SetNoStore()
        response.AppendHeader("X-Robots-Tag", "noindex, nofollow")
        response.ContentType = "text/plain"
        response.Write("Feed non disponibile")
    End Sub

    Private Shared Function IsSignedIn(ByVal context As HttpContext, ByVal companyId As Integer) As Boolean
        If context Is Nothing OrElse context.Session Is Nothing Then Return False
        Return (SessionInteger(context, "LoginId") > 0 OrElse SessionInteger(context, "LoginID") > 0) AndAlso
               SessionInteger(context, "AuthenticatedAziendaID") = companyId
    End Function

    Private Shared Function SessionInteger(ByVal context As HttpContext, ByVal key As String) As Integer
        Dim parsed As Integer
        If Integer.TryParse(Convert.ToString(context.Session(key), CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, parsed) Then Return parsed
        Return 0
    End Function

    Friend Shared Function TextFor(ByVal scopeKey As String, ByVal companyId As Integer, ByVal reader As Func(Of Boolean, Dictionary(Of Integer, String)), ByVal nowUtc As DateTime) As String
        If String.IsNullOrEmpty(scopeKey) Then Return DefaultText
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
        If snapshot Is Nothing OrElse snapshot.Hidden Is Nothing Then Return DefaultText
        If companyId <= 0 Then Return If(snapshot.Hidden.Count > 0, DefaultText, Nothing)
        Dim text As String = Nothing
        If Not snapshot.Hidden.TryGetValue(companyId, text) Then Return Nothing
        Return If(String.IsNullOrWhiteSpace(text), DefaultText, text.Trim())
    End Function

    Private Shared Function Reload(ByVal previous As Snapshot, ByVal reader As Func(Of Boolean, Dictionary(Of Integer, String)), ByVal nowUtc As DateTime) As Snapshot
        Try
            Dim values As Dictionary(Of Integer, String) = Nothing
            Try
                values = reader(True)
            Catch ex As MySqlException When ex.Number = 1054
                ' manca una delle due colonne: si rilegge la sola scelta, cosi una scritta assente non rende pubblici i prezzi
                values = reader(False)
            End Try
            Return New Snapshot(values, nowUtc, nowUtc.Add(Fresh))
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            Return New Snapshot(New Dictionary(Of Integer, String)(), nowUtc, nowUtc.Add(Fresh))
        Catch ex As MySqlException When (ex.Number = 1142 OrElse ex.Number = 1143) AndAlso (previous Is Nothing OrElse previous.Hidden Is Nothing)
            ' l'account del sito non ha mai potuto leggere la scelta su questo database: come se non ci fosse, altrimenti il negozio resterebbe senza prezzi per sempre
            Return New Snapshot(New Dictionary(Of Integer, String)(), nowUtc, nowUtc.Add(Fresh))
        Catch
            If previous IsNot Nothing AndAlso previous.Hidden IsNot Nothing AndAlso nowUtc - previous.GoodUtc <= KeepLastGood Then Return New Snapshot(previous.Hidden, previous.GoodUtc, nowUtc.Add(RetryAfterError))
            Return New Snapshot(Nothing, DateTime.MinValue, nowUtc.Add(RetryAfterError))
        End Try
    End Function

    Private Shared Function ReadHiddenCompanies(ByVal withText As Boolean) As Dictionary(Of Integer, String)
        Dim values As New Dictionary(Of Integer, String)()
        Using connection As New MySqlConnection(System.Configuration.ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            Using command As New MySqlCommand("SELECT AziendeId, " & If(withText, "TestoPrezziNascosti", "NULL") & " AS Testo FROM aziende_ecommerce WHERE PrezziSoloDopoAccesso = 1", connection)
                command.CommandTimeout = 5
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        values(Convert.ToInt32(reader("AziendeId"), CultureInfo.InvariantCulture)) = If(reader.IsDBNull(1), String.Empty, Convert.ToString(reader("Testo"), CultureInfo.InvariantCulture))
                    End While
                End Using
            End Using
        End Using
        Return values
    End Function
End Class
