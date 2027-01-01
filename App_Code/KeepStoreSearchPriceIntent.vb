Option Strict On
Option Explicit On

Imports System
Imports System.Globalization
Imports System.Text.RegularExpressions

' SUGGEST-PRICE-INTENT-1A: nel testo cercato un numero e un prezzo SOLO se accanto c'e scritto "euro" o il simbolo dell'euro.
' Classe pura (nessun accesso a database, sessione o richiesta): Tools\Test-SuggestPriceIntent.ps1 la compila e la prova da sola.
' Ordine: intervallo ("da 100 a 200 euro"), massimo ("sotto 20 euro"), minimo ("oltre 200 euro"), importo da solo ("50 euro" = massimo).
' Dal testo si toglie solo il tratto riconosciuto. "1.000 euro" vale mille.
Public NotInheritable Class KeepStoreSearchPriceIntent

    Private Sub New()
    End Sub

    Private Const Cur As String = "(?:\u20AC|euro)"
    Private Const CurAfter As String = "\s*" & Cur & "(?!\w)"

    Private Shared Function Num(ByVal name As String) As String
        Return "(?<![\w.,])(?<" & name & ">[1-9][0-9]{0,2}(?:\.[0-9]{3})+(?:,[0-9]{1,2})?|[0-9]+(?:[.,][0-9]{1,2})?)(?![.,]?[0-9])"
    End Function

    Private Shared ReadOnly Priced As String = "(?:(?:\u20AC|euro\b)\s*" & Num("n") & "(?!\w)|" & Num("n") & CurAfter & ")"

    Private Shared ReadOnly RangeRx As New Regex(
        "\b(?:da|tra|fra)\s+(?:\u20AC\s*)?" & Num("a") & "(?:" & CurAfter & "|(?!\w))\s*(?:(?:fino\s+)?a|e|-)\s*(?:\u20AC\s*)?" & Num("b") & "(?:" & CurAfter & "|(?!\w))",
        RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly MaxRx As New Regex(
        "\b(?:sotto|entro|max|massimo|fino\s+ai?|meno\s+di|non\s+oltre|non\s+pi[u\u00F9]\s+di)\s*(?:i\s+)?" & Priced,
        RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly MinRx As New Regex(
        "\b(?:oltre|sopra|almeno|min|minimo|pi[u\u00F9]\s+di|a\s+partire\s+da)\s*(?:i\s+)?" & Priced,
        RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly BareRx As New Regex(
        "(?:(?<!\w)\u20AC\s*" & Num("n") & "(?!\w)|" & Num("n") & CurAfter & ")(?:\s*(?:max|massimo|entro)\b)?",
        RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly HasCurRx As New Regex("\u20AC|euro", RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)
    Private Shared ReadOnly ThousandsRx As New Regex("^[0-9]{1,3}(?:\.[0-9]{3})+(?:,[0-9]{1,2})?$", RegexOptions.CultureInvariant)

    ''' <summary>Restituisce il testo senza il tratto del prezzo; minPrice e maxPrice restano 0 se non c'e un prezzo scritto con la valuta.</summary>
    Public Shared Function Extract(ByVal text As String, ByRef minPrice As Decimal, ByRef maxPrice As Decimal) As String
        minPrice = 0D
        maxPrice = 0D
        If String.IsNullOrEmpty(text) Then Return String.Empty
        Dim work As String = text

        For Each m As Match In RangeRx.Matches(work)
            If Not HasCurRx.IsMatch(m.Value) Then Continue For
            Dim a As Decimal = ParseAmount(m.Groups("a").Value)
            Dim b As Decimal = ParseAmount(m.Groups("b").Value)
            If a <= 0D OrElse b <= 0D Then Continue For
            minPrice = Math.Min(a, b)
            maxPrice = Math.Max(a, b)
            Return Cut(work, m)
        Next

        Dim found As Boolean = False
        Dim mx As Match = MaxRx.Match(work)
        If mx.Success Then
            Dim v As Decimal = ParseAmount(mx.Groups("n").Value)
            If v > 0D Then
                maxPrice = v
                work = Cut(work, mx)
                found = True
            End If
        End If
        Dim mn As Match = MinRx.Match(work)
        If mn.Success Then
            Dim v As Decimal = ParseAmount(mn.Groups("n").Value)
            If v > 0D Then
                minPrice = v
                work = Cut(work, mn)
                found = True
            End If
        End If
        If found Then Return work

        Dim bare As Match = BareRx.Match(work)
        If bare.Success Then
            Dim v As Decimal = ParseAmount(bare.Groups("n").Value)
            If v > 0D Then
                maxPrice = v
                work = Cut(work, bare)
            End If
        End If
        Return work
    End Function

    Private Shared Function Cut(ByVal text As String, ByVal m As Match) As String
        Return text.Remove(m.Index, m.Length).Insert(m.Index, " ")
    End Function

    Private Shared Function ParseAmount(ByVal raw As String) As Decimal
        Dim s As String = If(raw, String.Empty).Trim()
        If s.Length = 0 Then Return 0D
        If ThousandsRx.IsMatch(s) Then s = s.Replace(".", String.Empty)
        s = s.Replace(","c, "."c)
        Dim n As Decimal
        If Not Decimal.TryParse(s, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, n) Then Return 0D
        If n <= 0D OrElse n > 9999999D Then Return 0D
        Return Math.Round(n, 2, MidpointRounding.AwayFromZero)
    End Function

End Class
