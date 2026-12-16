Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Text

' SITE-PERF-2C4: testo degli articoli abilitati (sovrainsieme delle righe della vista del listino, SITE-PDP-COMPANION-INDEX-CACHE-1A) per le passate "code" e "description" di "Spesso acquistati insieme" (articolo.aspx.vb).
' Trova in memoria gli id candidati, SEMPRE un sovrainsieme del LIKE di MySQL usato dalla query (UPPER(COALESCE(campo,'')) LIKE
' '%PAROLA%' e la forma senza '-' e ' '): per ogni campo si tengono solo A-Z e 0-9 (togliere caratteri aggiunge corrispondenze,
' non ne toglie) e un campo con un carattere oltre 0x7F nel testo ORIGINALE rende la riga sempre candidata (la collazione del
' database puo confrontarlo con una lettera ASCII). Le parole arrivano gia normalizzate in A-Z0-9 (BuildTokenWhere). La query
' finale resta quella di prima, con il suo WHERE: qui si decide solo su quali id eseguirla. Letto una volta per richiesta, mai
' tenuto fra richieste.
Public NotInheritable Class PdpCompanionTextIndex
    Private Const Separator As Char = "|"c
    Private Const CodeNonAscii As Byte = 1
    Private Const DescriptionNonAscii As Byte = 2
    Private Const VariantNonAscii As Byte = 4

    Private ReadOnly _ids As New List(Of Integer)()
    Private ReadOnly _code As New List(Of String)()
    Private ReadOnly _description As New List(Of String)()
    Private ReadOnly _variant As New List(Of String)()
    Private ReadOnly _flags As New List(Of Byte)()

    ' Colonne attese: id, Codice, Descrizione1, Descrizione2, ColoreDescrizione, TagliaDescrizione, Barcode.
    Public Sub New(ByVal table As DataTable)
        If table Is Nothing Then Throw New ArgumentNullException("table")
        For Each row As DataRow In table.Rows
            Dim id As Integer = Convert.ToInt32(row("id"))
            Dim flags As Byte = 0
            _ids.Add(id)
            _code.Add(Fold(flags, CodeNonAscii, row("Codice")))
            _description.Add(Fold(flags, DescriptionNonAscii, row("Descrizione1"), row("Descrizione2")))
            _variant.Add(Fold(flags, VariantNonAscii, row("ColoreDescrizione"), row("TagliaDescrizione"), row("Barcode")))
            _flags.Add(flags)
        Next
    End Sub

    Public ReadOnly Property Count As Integer
        Get
            Return _ids.Count
        End Get
    End Property

    ' Id distinti in ordine crescente delle righe che potrebbero soddisfare il LIKE di almeno una parola.
    Public Function FindCandidateIds(ByVal tokens As IList(Of String), ByVal includeCode As Boolean,
                                     ByVal includeDescription As Boolean, ByVal includeVariant As Boolean) As List(Of Integer)
        Dim found As New SortedSet(Of Integer)()
        If tokens Is Nothing OrElse tokens.Count = 0 Then Return New List(Of Integer)()
        Dim nonAsciiMask As Byte = 0
        If includeCode Then nonAsciiMask = nonAsciiMask Or CodeNonAscii
        If includeDescription Then nonAsciiMask = nonAsciiMask Or DescriptionNonAscii
        If includeVariant Then nonAsciiMask = nonAsciiMask Or VariantNonAscii

        For i As Integer = 0 To _ids.Count - 1
            If (_flags(i) And nonAsciiMask) <> 0 Then
                found.Add(_ids(i))
                Continue For
            End If
            For Each token As String In tokens
                If String.IsNullOrEmpty(token) Then Continue For
                If (includeCode AndAlso _code(i).IndexOf(token, StringComparison.Ordinal) >= 0) OrElse
                   (includeDescription AndAlso _description(i).IndexOf(token, StringComparison.Ordinal) >= 0) OrElse
                   (includeVariant AndAlso _variant(i).IndexOf(token, StringComparison.Ordinal) >= 0) Then
                    found.Add(_ids(i))
                    Exit For
                End If
            Next
        Next
        Return New List(Of Integer)(found)
    End Function

    ' Ogni campo in forma A-Z0-9, campi separati da un carattere che nessuna parola contiene. Un campo con caratteri oltre
    ' 0x7F e scomposto (NFKD: lettere accentate, forme larghe, apici, legature compatibili diventano ASCII); segni combinanti,
    ' caratteri di formato o controllo, punteggiatura, simboli e spazi si tolgono (togliere aggiunge corrispondenze); una lettera
    ' o cifra che resta non ASCII (per esempio ß, æ, ı, altri alfabeti) puo valere una lettera ASCII per la collazione: riga
    ' sempre candidata per quel gruppo di campi.
    Private Shared Function Fold(ByRef flags As Byte, ByVal nonAsciiFlag As Byte, ByVal ParamArray values As Object()) As String
        Dim sb As New StringBuilder()
        For Each value As Object In values
            sb.Append(Separator)
            If value Is Nothing OrElse Convert.IsDBNull(value) Then Continue For
            Dim text As String = Convert.ToString(value)
            Dim hasNonAscii As Boolean = False
            For Each ch As Char In text
                If Convert.ToInt32(ch) > &H7F Then hasNonAscii = True : Exit For
            Next
            If hasNonAscii Then
                Try
                    text = text.Normalize(NormalizationForm.FormKD)
                Catch ex As ArgumentException
                    flags = flags Or nonAsciiFlag
                    Continue For
                End Try
            End If
            For Each ch As Char In text
                If ch >= "A"c AndAlso ch <= "Z"c OrElse ch >= "0"c AndAlso ch <= "9"c Then
                    sb.Append(ch)
                ElseIf ch >= "a"c AndAlso ch <= "z"c Then
                    sb.Append(Char.ToUpperInvariant(ch))
                ElseIf Convert.ToInt32(ch) > &H7F AndAlso MayEqualAsciiLetterOrDigit(ch) Then
                    flags = flags Or nonAsciiFlag
                End If
            Next
        Next
        sb.Append(Separator)
        Return sb.ToString()
    End Function

    Private Shared Function MayEqualAsciiLetterOrDigit(ByVal ch As Char) As Boolean
        Select Case Char.GetUnicodeCategory(ch)
            Case Globalization.UnicodeCategory.NonSpacingMark, Globalization.UnicodeCategory.SpacingCombiningMark,
                 Globalization.UnicodeCategory.EnclosingMark, Globalization.UnicodeCategory.Format,
                 Globalization.UnicodeCategory.Control, Globalization.UnicodeCategory.SpaceSeparator,
                 Globalization.UnicodeCategory.LineSeparator, Globalization.UnicodeCategory.ParagraphSeparator,
                 Globalization.UnicodeCategory.ConnectorPunctuation, Globalization.UnicodeCategory.DashPunctuation,
                 Globalization.UnicodeCategory.OpenPunctuation, Globalization.UnicodeCategory.ClosePunctuation,
                 Globalization.UnicodeCategory.InitialQuotePunctuation, Globalization.UnicodeCategory.FinalQuotePunctuation,
                 Globalization.UnicodeCategory.OtherPunctuation, Globalization.UnicodeCategory.MathSymbol,
                 Globalization.UnicodeCategory.CurrencySymbol, Globalization.UnicodeCategory.ModifierSymbol,
                 Globalization.UnicodeCategory.OtherSymbol
                Return False
            Case Else
                Return True
        End Select
    End Function
End Class
