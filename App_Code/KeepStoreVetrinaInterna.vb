Imports System
Imports System.Globalization

' VETRINA-INTERNA-TOTEM-1A. Regole della vetrina per TV o totem (vetrina_interna.aspx), funzioni pure provate da Tools/Test-VetrinaInterna.ps1.
' Decisione del PO (02/12/2026): senza chiave solo il listino pubblico dell'azienda del sito; gli altri listini solo con la chiave segreta
' dell'azienda nel link (tabella vetrina_interna_chiavi, docs/VETRINA_INTERNA_DB_SCRIPTS.md).
Public NotInheritable Class KeepStoreVetrinaInterna
    Public Const KeyLength As Integer = 48
    Public Const MaxIntegerDigits As Integer = 5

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
    Public Shared Function AllowedPriceList(ByVal requested As Integer, ByVal publicPriceListId As Integer, ByVal keyGiven As String, ByVal keyStored As String) As Integer
        If publicPriceListId <= 0 OrElse requested < 0 Then Return 0
        If requested = 0 OrElse requested = publicPriceListId Then Return publicPriceListId
        If KeysMatch(keyGiven, keyStored) Then Return requested
        Return 0
    End Function

    ' Prezzo -> nomi delle immagini delle cifre, dalla piu significativa: interi (al massimo 5), "v" (virgola), due decimali.
    ' Centesimi arrotondati a meta verso l'alto (regola dello Stato). Nullo, non numerico, <= 0 o oltre 99999,99 = Nothing (nessuna cifra).
    Public Shared Function PriceDigitImages(ByVal price As Object) As String()
        If price Is Nothing OrElse Convert.IsDBNull(price) Then Return Nothing
        Dim amount As Decimal
        Try
            amount = Convert.ToDecimal(price, CultureInfo.InvariantCulture)
        Catch ex As FormatException
            Return Nothing
        Catch ex As InvalidCastException
            Return Nothing
        Catch ex As OverflowException
            Return Nothing
        End Try
        Dim cents As Decimal = Math.Round(amount * 100D, 0, MidpointRounding.AwayFromZero)
        If cents <= 0D Then Return Nothing
        Dim text As String = Decimal.ToInt64(cents).ToString(CultureInfo.InvariantCulture)
        If text.Length < 3 Then text = text.PadLeft(3, "0"c)
        Dim integerPart As String = text.Substring(0, text.Length - 2)
        If integerPart.Length > MaxIntegerDigits Then Return Nothing
        Dim result As New System.Collections.Generic.List(Of String)()
        For Each ch As Char In integerPart
            result.Add(ch.ToString())
        Next
        result.Add("v")
        result.Add(text.Substring(text.Length - 2, 1))
        result.Add(text.Substring(text.Length - 1, 1))
        Return result.ToArray()
    End Function
End Class
