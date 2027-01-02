Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Security.Cryptography
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

Public NotInheritable Class StorefrontSeoTenantContext
    Private Const ContextItemKey As String = "KeepStore.StorefrontSeoTenant"
    Private Const TenantListCacheKeyPrefix As String = "KeepStore.StorefrontSeoTenant.All"

    Private Sub New()
    End Sub

    Public Shared Function Resolve(ByVal context As HttpContext) As StorefrontSeoTenantIdentity
        If context Is Nothing OrElse context.Request Is Nothing Then Return Nothing

        Dim cachedForRequest As StorefrontSeoTenantIdentity = TryCast(context.Items(ContextItemKey), StorefrontSeoTenantIdentity)
        If cachedForRequest IsNot Nothing Then Return cachedForRequest

        Dim identities As IList(Of StorefrontSeoTenantIdentity) = LoadConfiguredTenants()
        Dim requestHost As String = StorefrontCanonicalHostPolicy.NormalizeHost(context.Request.Url.DnsSafeHost)
        Dim selected As StorefrontSeoTenantIdentity = StorefrontCanonicalHostPolicy.SelectExactTenant(
            identities,
            requestHost,
            context.Request.IsLocal)

        If selected IsNot Nothing Then context.Items(ContextItemKey) = selected
        Return selected
    End Function

    Public Shared Function BuildCanonicalUrl(ByVal context As HttpContext,
                                             ByVal relativePathAndQuery As String) As String
        Return StorefrontCanonicalHostPolicy.BuildCanonicalUrl(Resolve(context), relativePathAndQuery)
    End Function

    Public Shared Function BuildCanonicalUrl(ByVal page As System.Web.UI.Page,
                                             ByVal relativePathAndQuery As String) As String
        If page Is Nothing Then Return String.Empty
        Return BuildCanonicalUrl(HttpContext.Current, relativePathAndQuery)
    End Function

    Public Shared Function BrandName(ByVal context As HttpContext) As String
        Dim tenant As StorefrontSeoTenantIdentity = Resolve(context)
        If tenant Is Nothing OrElse String.IsNullOrWhiteSpace(tenant.CompanyName) Then Return "KeepStore"
        Return tenant.CompanyName.Trim()
    End Function

    Private Shared _lastGoodTenants As IList(Of StorefrontSeoTenantIdentity)
    Private Shared _lastGoodTicks As Long

    Private Shared Function LoadConfiguredTenants() As IList(Of StorefrontSeoTenantIdentity)
        Dim result As New List(Of StorefrontSeoTenantIdentity)()
        Try
            Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
            If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return result

            Dim cacheKey As String = BuildTenantListCacheKey(settings.ConnectionString)
            Dim fromCache As IList(Of StorefrontSeoTenantIdentity) = TryCast(HttpRuntime.Cache(cacheKey), IList(Of StorefrontSeoTenantIdentity))
            If fromCache IsNot Nothing Then Return fromCache

            Const sql As String = "SELECT Id, Nome, Descrizione, url1, url2, LogoWeb, ListinoDefault, telefono, email FROM aziende ORDER BY Id"
            Using connection As New MySqlConnection(settings.ConnectionString)
                connection.Open()
                Using command As New MySqlCommand(sql, connection)
                    command.CommandType = CommandType.Text
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            Dim identity As StorefrontSeoTenantIdentity = StorefrontCanonicalHostPolicy.CreateTenant(
                                SafeReaderInteger(reader, "Id"),
                                SafeReaderString(reader, "Nome"),
                                SafeReaderString(reader, "Descrizione"),
                                SafeReaderString(reader, "url1"),
                                SafeReaderString(reader, "url2"),
                                SafeReaderString(reader, "LogoWeb"),
                                SafeReaderInteger(reader, "ListinoDefault"))
                            If identity IsNot Nothing Then
                                identity.SupportPhone = SafeReaderString(reader, "telefono")
                                identity.SupportEmail = SafeReaderString(reader, "email")
                                result.Add(identity)
                            End If
                        End While
                    End Using
                End Using
                AttachLegalProfiles(connection, result)
                AttachPaymentMethods(connection, result)
            End Using
            HttpRuntime.Cache.Insert(cacheKey,
                                     CType(result, IList(Of StorefrontSeoTenantIdentity)),
                                     Nothing,
                                     DateTime.UtcNow.AddMinutes(10),
                                     System.Web.Caching.Cache.NoSlidingExpiration)
            ' SITE-DB-DOWN-503-1A: ultimo elenco letto bene, da usare solo se la prossima lettura fallisce.
            _lastGoodTenants = CType(result, IList(Of StorefrontSeoTenantIdentity))
            _lastGoodTicks = DateTime.UtcNow.Ticks
        Catch ex As Exception
            result.Clear()
            If KeepStoreDatabaseAvailability.HasDatabaseError(ex) Then KeepStoreDatabaseAvailability.ReportFailure()
            ' Lettura fallita: per un'ora vale l'ultimo elenco buono (la scelta resta per host), cosi un guasto non diventa «host sconosciuto».
            Dim lastGood As IList(Of StorefrontSeoTenantIdentity) = _lastGoodTenants
            If lastGood IsNot Nothing AndAlso DateTime.UtcNow.Ticks - _lastGoodTicks < TimeSpan.TicksPerHour Then Return lastGood
        End Try
        Return result
    End Function

    ' Dati societari: lettura SEPARATA e facoltativa. La query completa comprende la sede legale (SL_*); se fallisce (colonne assenti in un database piu vecchio,
    ' tempo scaduto) se ne prova UNA volta una ridotta con le sole colonne che Page.master legge gia (nome, P.IVA, sede operativa): cosi' l'indirizzo di
    ' Contattaci non dipende dalle colonne SL_*. Se anche il ridotto fallisce: nessun profilo e il sito non cambia. Il primo lettore e gia chiuso; si aggancia
    ' prima che l'elenco entri in cache.
    Private Shared Sub AttachLegalProfiles(ByVal connection As MySqlConnection, ByVal identities As IList(Of StorefrontSeoTenantIdentity))
        Dim profiles As List(Of StorefrontCompanyLegalProfile) = ReadLegalProfiles(connection, "SELECT Id, RagioneSociale, Indirizzo, Cap, Citta, Provincia, Piva, SL_Indirizzo, SL_CAP, SL_Citta, SL_Provincia FROM aziende ORDER BY Id")
        If profiles Is Nothing Then profiles = ReadLegalProfiles(connection, "SELECT Id, RagioneSociale, Indirizzo, Cap, Citta, Provincia, Piva FROM aziende ORDER BY Id")
        StorefrontCanonicalHostPolicy.ApplyLegalProfiles(identities, profiles)
    End Sub

    ' Nothing = lettura fallita: la lista si costruisce per intero prima di restituirla (nessun profilo parziale).
    Private Shared Function ReadLegalProfiles(ByVal connection As MySqlConnection, ByVal sql As String) As List(Of StorefrontCompanyLegalProfile)
        Try
            Dim profiles As New List(Of StorefrontCompanyLegalProfile)()
            Using command As New MySqlCommand(sql, connection)
                command.CommandType = CommandType.Text
                command.CommandTimeout = 5
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        Dim companyId As Integer = SafeReaderInteger(reader, "Id")
                        Dim profile As StorefrontCompanyLegalProfile = StorefrontCanonicalHostPolicy.CreateLegalProfile(companyId, Function(name As String) SafeReaderString(reader, name))
                        If profile IsNot Nothing Then profiles.Add(profile)
                    End While
                End Using
            End Using
            Return profiles
        Catch
            Return Nothing
        End Try
    End Function
    ' Metodi di pagamento pubblici: terza lettura SEPARATA e facoltativa; nessuna eccezione esce da qui e le altre informazioni dell'identita restano. Si leggono solo
    ' AziendeID, id, Descrizione, Ordinamento e OnLine: mai Informazioni (IBAN e dati di persone) ne img. Regola, piu stretta di quella del carrello e mai piu larga: Abilitato,
    ' Web (pubblico), tetto positivo, Contrassegno=0, costi non nulli. OnLine=0 (nessun gateway) e OnLine=2 (PayPal) solo se non hanno configurazioni bancarie attive; PayPal si
    ' nomina poi solo se e pronto E la richiesta lo consente (vedi ReadPaymentMethods e il piede). OnLine=3 (carta, Banca Sella) solo con UNA
    ' configurazione attiva distinta per azienda E metodo (stesso DISTINCT del carrello) con un shopLogin valido (token senza il segnaposto GESPAY): l'avvio sceglie
    ' proprio quel login (BancaSellaCallback.SelectStartLogin, la riga del metodo prima del ripiego aziendale), anche se l'azienda ha altre righe. IwBank resta fuori.
    Private Const PaymentMethodsSql As String = "SELECT p.AziendeID, p.id, p.Descrizione, p.Ordinamento, p.OnLine FROM pagamentitipo p LEFT JOIN (SELECT d.AziendeId, d.PagamentiTipoId, COUNT(*) AS ConfigCount, MAX(NULLIF(TRIM(d.shopLogin),'') IS NOT NULL AND TRIM(d.shopLogin) REGEXP '^[A-Za-z0-9_-]+$' AND UPPER(TRIM(d.shopLogin)) <> 'GESPAY') AS HasLogin FROM (SELECT DISTINCT AziendeId, PagamentiTipoId, URL1, URL2, Nome, shopLogin FROM vbancasella_azienda WHERE Attivo=1) d GROUP BY d.AziendeId, d.PagamentiTipoId) c ON c.AziendeId=p.AziendeID AND c.PagamentiTipoId=p.id WHERE p.Abilitato=1 AND p.Web=1 AND p.CostoMassimo>0 AND COALESCE(p.Contrassegno,0)=0 AND p.CostoPercentuale IS NOT NULL AND p.CostoFisso IS NOT NULL AND ((p.OnLine IN (0,2) AND c.ConfigCount IS NULL) OR (p.OnLine=3 AND c.ConfigCount=1 AND c.HasLogin=1)) ORDER BY p.AziendeID, p.Ordinamento, p.Descrizione, p.id"

    Private Shared Sub AttachPaymentMethods(ByVal connection As MySqlConnection, ByVal identities As IList(Of StorefrontSeoTenantIdentity))
        Try
            Dim methods As List(Of StorefrontPaymentMethod) = ReadPaymentMethods(connection)
            StorefrontCanonicalHostPolicy.ApplyPaymentMethods(identities, methods)
        Catch
            ' lettura facoltativa: un guasto qui non toglie nulla alle altre informazioni dell'identita
        End Try
    End Sub

    ' Nothing = lettura fallita: nessun elenco, mai un elenco parziale.
    Private Shared Function ReadPaymentMethods(ByVal connection As MySqlConnection) As List(Of StorefrontPaymentMethod)
        Try
            Dim methods As New List(Of StorefrontPaymentMethod)()
            Using command As New MySqlCommand(PaymentMethodsSql, connection)
                command.CommandType = CommandType.Text
                command.CommandTimeout = 3
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        Dim method As StorefrontPaymentMethod = StorefrontCanonicalHostPolicy.CreatePaymentMethod(Function(name As String) SafeReaderString(reader, name))
                        If method IsNot Nothing Then methods.Add(method)
                    End While
                End Using
            End Using
            For k As Integer = 0 To methods.Count - 1
                If methods(k).OnLine = PayPalPaymentState.PAYPAL_ONLINE_VALUE Then
                    methods(k) = methods(k).WithGatewayReady(IsPayPalGatewayReady(methods(k).CompanyId, methods(k).MethodId))
                End If
            Next
            Return methods
        Catch
            Return Nothing
        End Try
    End Function

    ' Prontezza di PayPal per UN metodo di UN'azienda: la configurazione si carica con il codice del carrello (stesso repository, stesse condizioni) e se ne tiene solo il
    ' verdetto. L'oggetto e locale e si scarta subito: mai in cache, di lui si legge soltanto il verdetto e nessun campo di credenziale passa di qui. Ogni guasto vale "non pronto".
    Private Shared Function IsPayPalGatewayReady(ByVal companyId As Integer, ByVal methodId As Integer) As Boolean
        Try
            Dim cfg As PayPalCheckoutConfig = PayPalCheckoutConfig.LoadForCompanyPayment(companyId, methodId)
            Return cfg IsNot Nothing AndAlso cfg.IsConfigured
        Catch
            Return False
        End Try
    End Function

    Public Shared Function ConfiguredDatabaseScopeKey() As String
        Try
            Dim settings As ConnectionStringSettings = ConfigurationManager.ConnectionStrings("EntropicConnectionString")
            If settings Is Nothing OrElse String.IsNullOrWhiteSpace(settings.ConnectionString) Then Return String.Empty
            Return BuildDatabaseScopeKey(settings.ConnectionString)
        Catch
            Return String.Empty
        End Try
    End Function

    Public Shared Function BuildDatabaseScopeKey(ByVal connectionString As String) As String
        If String.IsNullOrWhiteSpace(connectionString) Then Return String.Empty
        Dim builder As New MySqlConnectionStringBuilder(connectionString)
        Dim databaseIdentity As String = StorefrontCanonicalHostPolicy.NormalizeHost(builder.Server) & "|" &
                                         builder.Port.ToString() & "|" &
                                         Convert.ToString(builder.Database).Trim().ToLowerInvariant()
        Using digest As SHA256 = SHA256.Create()
            Dim hash As Byte() = digest.ComputeHash(Encoding.UTF8.GetBytes(databaseIdentity))
            Dim encoded As New StringBuilder(hash.Length * 2)
            For Each value As Byte In hash
                encoded.Append(value.ToString("x2"))
            Next
            Return encoded.ToString()
        End Using
    End Function

    Private Shared Function BuildTenantListCacheKey(ByVal connectionString As String) As String
        Return TenantListCacheKeyPrefix & "." & BuildDatabaseScopeKey(connectionString)
    End Function

    Private Shared Function SafeReaderString(ByVal reader As IDataRecord, ByVal name As String) As String
        Try
            Dim ordinal As Integer = reader.GetOrdinal(name)
            If reader.IsDBNull(ordinal) Then Return String.Empty
            Return Convert.ToString(reader.GetValue(ordinal)).Trim()
        Catch
            Return String.Empty
        End Try
    End Function

    Private Shared Function SafeReaderInteger(ByVal reader As IDataRecord, ByVal name As String) As Integer
        Return SafeInteger(SafeReaderString(reader, name))
    End Function

    Private Shared Function SafeInteger(ByVal value As Object) As Integer
        Dim parsed As Integer = 0
        Integer.TryParse(Convert.ToString(value), parsed)
        Return parsed
    End Function
End Class
