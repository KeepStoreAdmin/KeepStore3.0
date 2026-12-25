Imports System
Imports System.Globalization

' VETRINA-INTERNA-TOTEM-1A. Regole della vetrina per TV o totem (vetrina_interna.aspx), funzioni pure provate da Tools/Test-VetrinaInterna.ps1.
' Decisione del PO (02/12/2026): senza chiave solo il listino pubblico dell'azienda del sito; gli altri listini solo con la chiave segreta
' dell'azienda nel link (tabella vetrina_interna_chiavi, docs/VETRINA_INTERNA_DB_SCRIPTS.md).
Public NotInheritable Class KeepStoreVetrinaInterna
    Public Const KeyLength As Integer = 48
    Public Const MaxCents As Long = 9999999999L

    Private Sub New()
    End Sub

    ' Valori di ?n= -> 0 = assente, -1 = non valido (ripetuto, vuoto, non solo cifre, fuori intervallo), altrimenti il listino.
    Public Shared Function ParsePriceList(ByVal values As String()) As Integer
        If values Is Nothing OrElse values.Length = 0 Then Return 0
        If values.Length <> 1 OrElse String.IsNullOrEmpty(values(0)) Then Return -1
        Dim value As Integer
        If Not Integer.TryParse(values(0), NumberStyles.None, CultureInfo.InvariantCulture, value) OrElse value <= 0 Then Return -1
        Return value
    End Function

    ' Valori di ?k= -> la chiave se e una sola, di 48 caratteri esadecimali maiuscoli; altrimenti Nothing.
    Public Shared Function ParseKey(ByVal values As String()) As String
        If values Is Nothing OrElse values.Length <> 1 Then Return Nothing
        Dim key As String = values(0)
        If key Is Nothing OrElse key.Length <> KeyLength Then Return Nothing
        For Each ch As Char In key
            If Not ((ch >= "0"c AndAlso ch <= "9"c) OrElse (ch >= "A"c AndAlso ch <= "F"c)) Then Return Nothing
        Next
        Return key
    End Function

    ' Confronto a tempo costante (nessun FixedTimeEquals in .NET Framework 4.x): entrambe di 48 caratteri, altrimenti falso.
    Public Shared Function KeysMatch(ByVal given As String, ByVal stored As String) As Boolean
        If given Is Nothing OrElse stored Is Nothing OrElse given.Length <> KeyLength OrElse stored.Length <> KeyLength Then Return False
        Dim diff As Integer = 0
        For i As Integer = 0 To KeyLength - 1
            diff = diff Or (Convert.ToInt32(given(i)) Xor Convert.ToInt32(stored(i)))
        Next
        Return diff = 0
    End Function

    ' Listino da mostrare: il pubblico se n e assente o uguale; un altro solo con la chiave giusta; 0 = niente (pagina vuota, 404).
    ' keyRequired (SITE-HIDDEN-PRICES-1A): l'azienda mostra i prezzi solo dopo l'accesso, quindi la chiave serve anche per il listino pubblico.
    Public Shared Function AllowedPriceList(ByVal requested As Integer, ByVal publicPriceListId As Integer, ByVal keyGiven As String, ByVal keyStored As String, Optional ByVal keyRequired As Boolean = False) As Integer
        If publicPriceListId <= 0 OrElse requested < 0 Then Return 0
        Dim effective As Integer = If(requested = 0, publicPriceListId, requested)
        If effective = publicPriceListId AndAlso Not keyRequired Then Return publicPriceListId
        If KeysMatch(keyGiven, keyStored) Then Return effective
        Return 0
    End Function

    ' VETRINA-INTERNA-REFRESH-1A. Prezzo -> centesimi (arrotondati a meta verso l'alto, regola dello Stato); 0 = nessun prezzo
    ' (nullo, non numerico, <= 0 o oltre 99.999.999,99).
    Public Shared Function PriceCents(ByVal price As Object) As Long
        If price Is Nothing OrElse Convert.IsDBNull(price) Then Return 0
        Dim amount As Decimal
        Try
            amount = Convert.ToDecimal(price, CultureInfo.InvariantCulture)
        Catch ex As FormatException
            Return 0
        Catch ex As InvalidCastException
            Return 0
        Catch ex As OverflowException
            Return 0
        End Try
        Dim cents As Decimal = Math.Round(amount * 100D, 0, MidpointRounding.AwayFromZero)
        If cents <= 0D OrElse cents > MaxCents Then Return 0
        Return Decimal.ToInt64(cents)
    End Function

    ' Centesimi -> testo come nel resto del sito (it-IT): "31,90 €", "1.234,56 €". Il simbolo e il codice U+20AC.
    Public Shared Function PriceText(ByVal cents As Long) As String
        If cents <= 0 Then Return String.Empty
        Return (cents / 100D).ToString("N2", CultureInfo.GetCultureInfo("it-IT")) & " " & Convert.ToChar(&H20AC)
    End Function

    ' VETRINA-INTERNA-DESIGN-1A (decisione del PO 03/12/2026): i bollini di offerta (offerta speciale, super offerta, sottocosto) solo con lo
    ' sconto vero del sito (StorefrontPriceState.ShowsDiscount); novita e ogni altro file aggiunto dal PO sempre.
    Public Shared Function ShowsBollino(ByVal fileName As String, ByVal discount As Boolean) As Boolean
        Return discount OrElse Not IsOfferBollino(fileName)
    End Function

    Private Shared Function IsOfferBollino(ByVal fileName As String) As Boolean
        If fileName Is Nothing Then Return False
        For Each name As String In New String() {"offertaSpeciale.gif", "superOfferta.png", "sottocosto.jpg"}
            If String.Equals(fileName, name, StringComparison.OrdinalIgnoreCase) Then Return True
        Next
        Return False
    End Function

    ' Nome del file del bollino (bollini_vetrina.path): un solo nome di file, niente cartelle, "..", ":" o caratteri di controllo;
    ' altrimenti Nothing (nessuna immagine). Gli spazi sono ammessi (l'indirizzo li codifica).
    Public Shared Function BollinoFileName(ByVal value As Object) As String
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return Nothing
        Dim name As String = Convert.ToString(value, CultureInfo.InvariantCulture).Trim()
        If name.Length = 0 OrElse name.Length > 200 OrElse name.Contains("..") Then Return Nothing
        For Each ch As Char In name
            If ch = "/"c OrElse ch = "\"c OrElse ch = ":"c OrElse Char.IsControl(ch) Then Return Nothing
        Next
        Return name
    End Function
End Class
