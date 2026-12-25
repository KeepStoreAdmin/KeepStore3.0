Option Strict On
Option Explicit On

Imports System
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

' SITE-SALES-MODE-1A: a chi vende il negozio (privati, aziende o entrambi) e con quali condizioni nasce un nuovo cliente.
' Le scelte stanno nel database, una riga per azienda (aziende_ecommerce); quelle dei privati restano in aziende (ListinoUser, IvaTipo, CanOrder).
' Finche non si sceglie nulla la registrazione resta com'e sempre stata. I clienti gia iscritti non passano mai da qui.

Public Enum RegistrationCustomerType
    None = 0
    PrivateCustomer = 1
    Company = 2
    PublicBody = 3
End Enum

Public NotInheritable Class RegistrationTerms
    Public Property PriceListId As Integer
    Public Property VatMode As Integer
    Public Property CanOrder As Integer
End Class

Public NotInheritable Class KeepStoreSalesSettings
    ' 0 = non scelto (come sempre), 1 = solo privati, 2 = privati e aziende, 3 = solo aziende
    Public Property SalesTo As Integer
    Public Property UserPriceListId As Integer
    Public Property UserVatMode As Integer
    Public Property UserCanOrder As Integer
    ' Condizioni di aziende e Pubblica Amministrazione: Nothing = come il nuovo iscritto
    Public Property CompanyPriceListId As Integer?
    Public Property CompanyVatMode As Integer?
    Public Property CompanyCanOrder As Integer?

    Public ReadOnly Property IsChosen As Boolean
        Get
            Return SalesTo >= 1 AndAlso SalesTo <= 3
        End Get
    End Property

    Public Function Allows(ByVal customerType As RegistrationCustomerType) As Boolean
        If customerType = RegistrationCustomerType.None Then Return False
        If SalesTo = 1 Then Return customerType = RegistrationCustomerType.PrivateCustomer
        If SalesTo = 3 Then Return customerType <> RegistrationCustomerType.PrivateCustomer
        Return True
    End Function

    Public Function TermsFor(ByVal customerType As RegistrationCustomerType) As RegistrationTerms
        Dim terms As New RegistrationTerms() With {.PriceListId = UserPriceListId, .VatMode = UserVatMode, .CanOrder = UserCanOrder}
        If customerType = RegistrationCustomerType.Company OrElse customerType = RegistrationCustomerType.PublicBody Then
            If CompanyPriceListId.HasValue Then terms.PriceListId = CompanyPriceListId.Value
            If CompanyVatMode.HasValue Then terms.VatMode = CompanyVatMode.Value
            If CompanyCanOrder.HasValue Then terms.CanOrder = CompanyCanOrder.Value
        End If
        Return terms
    End Function

    ' Vuoto = si puo registrare. I controlli nuovi valgono solo se il negozio ha scelto a chi vende.
    Public Function RegistrationProblem(ByVal customerType As RegistrationCustomerType,
                                        ByVal vatNumber As String,
                                        ByVal taxCode As String) As String
        If Not IsChosen Then Return String.Empty
        If customerType = RegistrationCustomerType.None Then Return "Scegli come ti registri: privato, azienda o Pubblica Amministrazione."
        If Not Allows(customerType) Then
            Return If(SalesTo = 1,
                      "Su questo sito si possono registrare solo i privati.",
                      "Su questo sito si possono registrare solo le aziende e la Pubblica Amministrazione.")
        End If
        Dim vat As String = If(vatNumber, String.Empty).Trim()
        If customerType = RegistrationCustomerType.Company AndAlso Not KeepStoreSalesMode.IsItalianBusinessCode(vat) Then Return InvalidVatMessage
        If customerType = RegistrationCustomerType.PublicBody Then
            If Not KeepStoreSalesMode.IsItalianBusinessCode(If(taxCode, String.Empty).Trim()) Then
                Return "Il codice fiscale dell'ente non " & ChrW(232) & " corretto: scrivi le 11 cifre."
            End If
            If vat.Length > 0 AndAlso Not KeepStoreSalesMode.IsItalianBusinessCode(vat) Then Return InvalidVatMessage
        End If
        Return String.Empty
    End Function

    Private Shared ReadOnly InvalidVatMessage As String = "La partita IVA non " & ChrW(232) & " corretta: scrivi le 11 cifre, senza IT."
End Class

Public NotInheritable Class KeepStoreSalesMode
    Private Sub New()
    End Sub

    ' Partita IVA e codice fiscale numerico: 11 cifre, l'ultima e di controllo. Non dice se il codice e attivo.
    Public Shared Function IsItalianBusinessCode(ByVal value As String) As Boolean
        If value Is Nothing OrElse value.Length <> 11 Then Return False
        Dim sum As Integer = 0
        Dim allZero As Boolean = True
        For i As Integer = 0 To 10
            If value(i) < "0"c OrElse value(i) > "9"c Then Return False
            Dim digit As Integer = AscW(value(i)) - AscW("0"c)
            If digit <> 0 Then allZero = False
            If i Mod 2 = 1 Then
                digit *= 2
                If digit > 9 Then digit -= 9
            End If
            sum += digit
        Next
        Return Not allZero AndAlso sum Mod 10 = 0
    End Function

    Public Shared Function Load(ByVal companyId As Integer) As KeepStoreSalesSettings
        Using connection As New MySqlConnection(ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString)
            connection.Open()
            Return Load(connection, companyId)
        End Using
    End Function

    ' Nothing = azienda non trovata. Tabella o colonne assenti = database non ancora allineato: nessuna scelta puo esistere, tutto come sempre.
    ' Ogni altro errore esce da qui: chi registra si ferma, non inventa condizioni.
    Public Shared Function Load(ByVal connection As MySqlConnection, ByVal companyId As Integer) As KeepStoreSalesSettings
        Try
            Return Read(connection, companyId, "SELECT a.ListinoUser, a.IvaTipo, a.CanOrder, e.VenditaA, e.ListinoNuovaAzienda, e.IvaNuovaAzienda, e.OrdinaNuovaAzienda " &
                                               "FROM aziende a LEFT JOIN aziende_ecommerce e ON e.AziendeId = a.id WHERE a.id = @companyId LIMIT 1")
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            Return Read(connection, companyId, "SELECT ListinoUser, IvaTipo, CanOrder, NULL, NULL, NULL, NULL FROM aziende WHERE id = @companyId LIMIT 1")
        End Try
    End Function

    Private Shared Function Read(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal sql As String) As KeepStoreSalesSettings
        Using command As New MySqlCommand(sql, connection)
            command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
            Using reader As MySqlDataReader = command.ExecuteReader(CommandBehavior.SingleRow)
                If Not reader.Read() Then Return Nothing
                Return Create(reader(0), reader(1), reader(2), reader(3), reader(4), reader(5), reader(6))
            End Using
        End Using
    End Function

    ' Un valore fuori elenco vale come non scelto.
    Public Shared Function Create(ByVal userPriceList As Object, ByVal userVat As Object, ByVal userCanOrder As Object,
                                  ByVal salesTo As Object, ByVal companyPriceList As Object, ByVal companyVat As Object,
                                  ByVal companyCanOrder As Object) As KeepStoreSalesSettings
        Return New KeepStoreSalesSettings() With {
            .UserPriceListId = Within(userPriceList, 1, Integer.MaxValue).GetValueOrDefault(0),
            .UserVatMode = Within(userVat, 1, 2).GetValueOrDefault(2),
            .UserCanOrder = If(OrderStorefrontContext.IsOrderAllowed(userCanOrder), 1, 0),
            .SalesTo = Within(salesTo, 1, 3).GetValueOrDefault(0),
            .CompanyPriceListId = Within(companyPriceList, 1, Integer.MaxValue),
            .CompanyVatMode = Within(companyVat, 1, 2),
            .CompanyCanOrder = Within(companyCanOrder, 0, 1)}
    End Function

    Private Shared Function Within(ByVal value As Object, ByVal minimum As Integer, ByVal maximum As Integer) As Integer?
        If value Is Nothing OrElse value Is DBNull.Value Then Return Nothing
        Dim parsed As Integer
        If TypeOf value Is Boolean Then
            parsed = If(DirectCast(value, Boolean), 1, 0)
        ElseIf Not Integer.TryParse(Convert.ToString(value, CultureInfo.InvariantCulture), NumberStyles.Integer, CultureInfo.InvariantCulture, parsed) Then
            Return Nothing
        End If
        If parsed < minimum OrElse parsed > maximum Then Return Nothing
        Return parsed
    End Function
End Class
