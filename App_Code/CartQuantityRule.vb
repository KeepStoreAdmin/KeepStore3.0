Imports System
Imports System.Globalization
Imports System.Text.RegularExpressions

' CART-QTY-INTEGER-1A: regola unica della quantita di una riga del carrello, come le vie di aggiunta e il carrello
' asincrono (cart_quantity_async.aspx.vb, checkout-ui.js): un numero intero da 1 a 9999. Il testo del campo si legge
' solo come cifre (mai con il parser dei prezzi: "0.500" diventava 500, "1e3" 1000); il valore salvato deve essere intero.
Public NotInheritable Class CartQuantityRule
    Public Const MaxLineQuantity As Integer = 9999
    Public Const InvalidLineQuantityMessage As String = "Inserisci una quantità intera da 1 a 9999."

    Private Shared ReadOnly LineTextPattern As New Regex("^[0-9]{1,4}$", RegexOptions.CultureInvariant)
    Private Shared ReadOnly DeltaTextPattern As New Regex("^-?[0-9]{1,4}$", RegexOptions.CultureInvariant)

    Private Sub New()
    End Sub

    Public Shared Function TryParseLineText(ByVal text As String, ByRef quantity As Integer) As Boolean
        quantity = 0
        If text Is Nothing Then Return False
        Dim trimmed As String = text.Trim()
        If Not LineTextPattern.IsMatch(trimmed) Then Return False
        Dim parsed As Integer
        If Not Integer.TryParse(trimmed, NumberStyles.None, CultureInfo.InvariantCulture, parsed) Then Return False
        If parsed < 1 OrElse parsed > MaxLineQuantity Then Return False
        quantity = parsed
        Return True
    End Function

    ' CART-QUANTITY-COMMA-1A: variazione di una riga (pezzi da aggiungere, o da togliere col segno meno; zero = nessuna variazione).
    ' Stessa lettura a sole cifre: con NumberStyles.Any "1,5" diventava 15 pezzi.
    Public Shared Function TryParseDeltaText(ByVal text As String, ByRef quantity As Integer) As Boolean
        quantity = 0
        If text Is Nothing Then Return False
        Dim trimmed As String = text.Trim()
        Return DeltaTextPattern.IsMatch(trimmed) AndAlso
               Integer.TryParse(trimmed, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, quantity)
    End Function

    Public Shared Function IsValidLineQuantity(ByVal quantity As Decimal) As Boolean
        Return quantity >= 1D AndAlso quantity <= MaxLineQuantity AndAlso Decimal.Truncate(quantity) = quantity
    End Function
End Class
