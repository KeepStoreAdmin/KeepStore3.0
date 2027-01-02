Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' TAGLIE-COLORI-SITO-1A. Regola unica: con taglie e colori accesi per l'azienda (aziende.TC) un articolo che ha
' varianti in articoli_tagliecolori si compra solo con una variante sua, scelta nella scheda. Con taglie e colori spenti, o per un
' articolo senza varianti, nulla cambia. Le pagine usano Required per il pulsante; il carrello usa SelectionAllowed, che decide.
' VARIANT-CHOICE-LIVE-1A. aziende.TC non si legge piu dalla sessione, che conserva il valore di quando il cliente e entrato:
' carrello e ordine lo rileggono dal database (EnabledLive); le pagine usano un valore condiviso di pochi secondi (Enabled),
' con chiave database e azienda risolta dall'host, fermo per tutta la richiesta. Session("TC") resta solo come ripiego delle pagine.
Public NotInheritable Class KeepStoreVariantChoice

    Public Const ChooseText As String = "Scegli taglia e colore"
    Private Const ItemsKey As String = "KeepStoreVariantChoice.Articles"
    Private Const PageValueKey As String = "KeepStoreVariantChoice.PageValue"
    Private Const LiveValueKey As String = "KeepStoreVariantChoice.LiveValue"
    Private Const SharedKeyPrefix As String = "KeepStore.VariantChoice."
    Private Const SharedSeconds As Integer = 10

    Private Sub New()
    End Sub

    ' Valore per le pagine: lo stesso per tutta la richiesta; al massimo vecchio di SharedSeconds. Se il database non risponde
    ' o l'azienda non e risolta la pagina resta al valore della sessione (il carrello invece rifiuta: vedi EnabledLive).
    Public Shared Function Enabled(ByVal ctx As HttpContext) As Boolean
        If ctx Is Nothing Then Return False
        Dim fixed As Object = ctx.Items(PageValueKey)
        If TypeOf fixed Is Boolean Then Return CBool(fixed)
        Dim value As Boolean
        Dim key As String = SharedKey(ctx)
        Dim remembered As Object = If(key.Length = 0, Nothing, HttpRuntime.Cache(key))
        If TypeOf remembered Is Boolean Then
            value = CBool(remembered)
        Else
            Try
                value = ReadLive(ctx)
                Remember(key, value)
            Catch
                value = SessionValue(ctx)
            End Try
        End If
        ctx.Items(PageValueKey) = value
        Return value
    End Function

    ' Valore per carrello e ordine: letto dal database in questa richiesta, mai dal valore delle pagine ne dalla sessione.
    ' Azienda non risolta, riga assente o errore di lettura risalgono al chiamante, che annulla l'operazione. La lettura
    ' aggiorna anche il valore delle pagine: dopo un rifiuto la scheda ricaricata mostra subito dove scegliere.
    Friend Shared Function EnabledLive(ByVal ctx As HttpContext) As Boolean
        If ctx Is Nothing Then Throw New InvalidOperationException("Variant choice setting is not available.")
        Dim fixed As Object = ctx.Items(LiveValueKey)
        If TypeOf fixed Is Boolean Then Return CBool(fixed)
        Dim value As Boolean = ReadLive(ctx)
        ctx.Items(LiveValueKey) = value
        ctx.Items(PageValueKey) = value
        Remember(SharedKey(ctx), value)
        Return value
    End Function

    Private Shared Function SessionValue(ByVal ctx As HttpContext) As Boolean
        If ctx Is Nothing OrElse ctx.Session Is Nothing Then Return False
        Dim value As Integer = 0
        Return Integer.TryParse(Convert.ToString(ctx.Session("TC"), CultureInfo.InvariantCulture), value) AndAlso value = 1
    End Function

    Private Shared Function CompanyId(ByVal ctx As HttpContext) As Integer
        Dim tenant As StorefrontSeoTenantIdentity = StorefrontSeoTenantContext.Resolve(ctx)
        If tenant Is Nothing Then Return 0
        Return tenant.CompanyId
    End Function

    Private Shared Function SharedKey(ByVal ctx As HttpContext) As String
        Dim company As Integer = CompanyId(ctx)
        Dim database As String = StorefrontSeoTenantContext.ConfiguredDatabaseScopeKey()
        If company <= 0 OrElse String.IsNullOrEmpty(database) Then Return String.Empty
        Return SharedKeyPrefix & database & "." & company.ToString(CultureInfo.InvariantCulture)
    End Function

    Private Shared Sub Remember(ByVal key As String, ByVal value As Boolean)
        If String.IsNullOrEmpty(key) Then Return
        HttpRuntime.Cache.Insert(key, value, Nothing, DateTime.UtcNow.AddSeconds(SharedSeconds), System.Web.Caching.Cache.NoSlidingExpiration)
    End Sub

    ' Connessione propria, fuori dalla transazione del carrello: nessun blocco sulla riga dell'azienda. NULL vale spento.
    Private Shared Function ReadLive(ByVal ctx As HttpContext) As Boolean
        Dim company As Integer = CompanyId(ctx)
        If company <= 0 Then Throw New InvalidOperationException("Variant choice setting: storefront is not resolved.")
        Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            conn.Open()
            Using cmd As New MySqlCommand("SELECT COALESCE(TC,0) FROM aziende WHERE Id=?companyId", conn)
                cmd.Parameters.Add("?companyId", MySqlDbType.Int32).Value = company
                Dim raw As Object = cmd.ExecuteScalar()
                If raw Is Nothing OrElse IsDBNull(raw) Then Throw New InvalidOperationException("Variant choice setting: storefront row is not available.")
                Return Convert.ToInt32(raw, CultureInfo.InvariantCulture) = 1
            End Using
        End Using
    End Function

    ' L'articolo ha varianti e va scelto nella scheda. Una sola lettura per richiesta, e soltanto con taglie e colori accesi.
    Public Shared Function Required(ByVal articleId As Integer) As Boolean
        Dim ctx As HttpContext = HttpContext.Current
        If articleId <= 0 OrElse Not Enabled(ctx) Then Return False
        Dim articles As HashSet(Of Integer) = TryCast(ctx.Items(ItemsKey), HashSet(Of Integer))
        If articles Is Nothing Then
            articles = LoadArticles()
            ctx.Items(ItemsKey) = articles
        End If
        Return articles.Contains(articleId)
    End Function

    ' Controllo del carrello sull'anagrafica (non sulla vista, che nasconde le varianti senza riga di giacenza): un articolo con
    ' varianti vuole una variante sua. Un errore di lettura risale al chiamante, che annulla l'operazione.
    Friend Shared Function SelectionAllowed(ByVal ctx As HttpContext, ByVal conn As MySqlConnection, ByVal transaction As MySqlTransaction,
                                            ByVal articleId As Integer, ByVal tcId As Integer) As Boolean
        If Not EnabledLive(ctx) Then Return True
        Using cmd As New MySqlCommand("SELECT COUNT(*), COALESCE(SUM(id=?tcId),0) FROM articoli_tagliecolori WHERE ArticoliId=?articleId", conn, transaction)
            cmd.Parameters.Add("?tcId", MySqlDbType.Int32).Value = tcId
            cmd.Parameters.Add("?articleId", MySqlDbType.Int32).Value = articleId
            Using reader As MySqlDataReader = cmd.ExecuteReader()
                If Not reader.Read() Then Return True
                If Convert.ToInt64(reader.GetValue(0), CultureInfo.InvariantCulture) = 0L Then Return True
                Return tcId > 0 AndAlso Convert.ToInt64(reader.GetValue(1), CultureInfo.InvariantCulture) > 0L
            End Using
        End Using
    End Function

    Public Shared Function ProductUrl(ByVal articleId As Integer) As String
        Return VirtualPathUtility.ToAbsolute("~/articolo.aspx") & "?id=" & articleId.ToString(CultureInfo.InvariantCulture)
    End Function

    ' "Taglia M, colore Rosso"; vuoto se mancano entrambi. Testo semplice: lo codifica chi lo scrive nella pagina.
    Public Shared Function Label(ByVal size As String, ByVal color As String) As String
        Dim sizeText As String = If(size, String.Empty).Trim()
        Dim colorText As String = If(color, String.Empty).Trim()
        If sizeText = String.Empty Then Return If(colorText = String.Empty, String.Empty, "Colore " & colorText)
        Return "Taglia " & sizeText & If(colorText = String.Empty, String.Empty, ", colore " & colorText)
    End Function

    ' La stessa etichetta dai valori letti dal database; vuota per un articolo senza varianti o una variante cancellata.
    Public Shared Function LabelFromData(ByVal size As Object, ByVal color As Object) As String
        Return Label(If(IsDBNull(size), String.Empty, Convert.ToString(size)), If(IsDBNull(color), String.Empty, Convert.ToString(color)))
    End Function

    Private Shared Function LoadArticles() As HashSet(Of Integer)
        Dim articles As New HashSet(Of Integer)()
        Try
            Using conn As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
                conn.Open()
                Using cmd As New MySqlCommand("SELECT DISTINCT ArticoliId FROM articoli_tagliecolori WHERE ArticoliId>0", conn)
                    Using reader As MySqlDataReader = cmd.ExecuteReader()
                        While reader.Read()
                            articles.Add(Convert.ToInt32(reader.GetValue(0), CultureInfo.InvariantCulture))
                        End While
                    End Using
                End Using
            End Using
        Catch ex As Exception
            ' Le pagine restano come prima; il carrello rifiuta comunque la riga senza variante.
            KeepStoreLog.Error("variant-choice", "Elenco degli articoli con varianti non letto: " & ex.GetType().Name, Nothing, HttpContext.Current)
        End Try
        Return articles
    End Function

End Class
