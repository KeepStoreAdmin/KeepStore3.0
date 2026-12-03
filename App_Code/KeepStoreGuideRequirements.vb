Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Linq
Imports System.Net
Imports System.Text
Imports System.Text.RegularExpressions

' HOME-AI-GUIDE-REQ-1A. Requisiti della guida "Aiutami a scegliere" letti dalla richiesta del cliente e cercati in Descrizione1 e
' Descrizione2 dell'articolo. Un requisito e un'etichetta da mostrare e un pattern usato due volte con lo stesso testo:
' in SQL (REGEXP_LIKE, chiave ReqScore prima del LIMIT) e qui (prova per riga). Pattern nel sottoinsieme comune a ICU e .NET
' (classi, alternanze, ?, {m,n}, lookahead negativo; nessun lookbehind ne flag) e costruiti solo con [a-z0-9] e modelli fissi.
' Regole: numero+unita con il contesto (RAM, disco, pollici), confine sulle cifre ("8gb" non in "128gb", "24" non in "240hz"),
' parole con cifre a confine ("i5" in "i5-1035g1", non in "i50"), parole solo alfabetiche "contiene" ("hdmi" in "2xhdmi").
' Nessun sinonimo e nessun significato ("economico", "studente"): restano al progetto HOME-AI-LLM-1A.
Public NotInheritable Class KeepStoreGuideRequirement
    Public Property Label As String
    Public Property Pattern As String
End Class

Public NotInheritable Class KeepStoreGuideRequirements
    Public Const MaxRequirements As Integer = 6
    Private Const MaxExcerpt As Integer = 60
    Private Const MaxTokenChars As Integer = 24
    Private Const NumStart As String = "(^|[^0-9.,])"
    ' Una caratteristica negata nella scheda ("Touch screen : No") non soddisfa il requisito; vale per ogni occorrenza.
    Private Const NotNegated As String = "(?![^:;]{0,25}: ?(no|non|assente)([^a-z]|$))"
    Private Shared ReadOnly MatchTimeout As TimeSpan = TimeSpan.FromMilliseconds(200)

    Private Shared ReadOnly StopWords As New HashSet(Of String)(StringComparer.Ordinal) From {
        "il", "la", "lo", "le", "gli", "un", "una", "uno", "di", "da", "in", "con", "per", "su", "tra", "fra", "del", "della", "dello",
        "dei", "degli", "delle", "al", "allo", "alla", "che", "mi", "ci", "ti", "serve", "servono", "cerco", "cerca", "voglio", "vorrei",
        "trova", "hai", "avete", "prodotto", "prodotti", "sotto", "entro", "max", "massimo", "minimo", "fino", "meno", "oltre", "euro",
        "eur", "buon", "buona", "economico", "economica", "tipo", "modello", "almeno", "circa", "non", "senza", "pero", "anche", "piu"}
    Private Shared ReadOnly RamWords As New HashSet(Of String)(StringComparer.Ordinal) From {"ram", "memoria", "ddr", "ddr3", "ddr4", "ddr5"}
    Private Shared ReadOnly DiskWords As New HashSet(Of String)(StringComparer.Ordinal) From {"ssd", "hdd", "disco", "dischi", "storage", "nvme"}
    Private Shared ReadOnly InchWords As New HashSet(Of String)(StringComparer.Ordinal) From {"pollici", "pollice", "inch", """"}
    Private Shared ReadOnly GenericUnits As New HashSet(Of String)(StringComparer.Ordinal) From {
        "hz", "khz", "ghz", "w", "mah", "mp", "ppm", "dpi", "mm", "cm", "kg", "ml", "lt", "v", "ms", "cd"}

    Private Sub New()
    End Sub

    Public Shared Function Parse(ByVal query As String) As List(Of KeepStoreGuideRequirement)
        Dim result As New List(Of KeepStoreGuideRequirement)()
        Dim tokens As List(Of String) = Tokenize(query)
        Dim i As Integer = 0
        While i < tokens.Count AndAlso result.Count < MaxRequirements
            Dim token As String = tokens(i)
            Dim nextToken As String = If(i + 1 < tokens.Count, tokens(i + 1), String.Empty)
            Dim afterNext As String = If(i + 2 < tokens.Count, tokens(i + 2), String.Empty)
            Dim previous As String = If(i > 0, tokens(i - 1), String.Empty)
            If token.Length > MaxTokenChars Then
                ' Parola anomala: nessun requisito (l'etichetta supererebbe il limite del validatore del browser).
                i += 1
                Continue While
            End If
            If IsNumber(token) Then
                Dim num As String = NumberPattern(token)
                Dim label As String = token.Replace(".", ",")
                If CapacityUnit(nextToken) <> String.Empty Then
                    Dim unit As String = CapacityUnit(nextToken)
                    Dim ramContext As Boolean = RamWords.Contains(afterNext) OrElse RamWords.Contains(previous)
                    Dim diskContext As Boolean = DiskWords.Contains(afterNext) OrElse DiskWords.Contains(previous)
                    If ramContext Then
                        Add(result, label & " GB RAM", RamPattern(num))
                    ElseIf diskContext Then
                        Add(result, label & " " & unit.ToUpperInvariant() & " disco", DiskPattern(num, unit))
                    Else
                        Add(result, label & " " & unit.ToUpperInvariant(), NumStart & num & " ?(" & UnitAlternatives(unit) & ")([^0-9a-z]|$)")
                    End If
                    i += If(ramContext AndAlso RamWords.Contains(afterNext) OrElse diskContext AndAlso DiskWords.Contains(afterNext), 3, 2)
                    Continue While
                ElseIf InchWords.Contains(nextToken) Then
                    Add(result, label & " pollici", NumStart & num & " ?(""|''|pollici|pollice)")
                    i += 2
                    Continue While
                ElseIf GenericUnits.Contains(nextToken) Then
                    Add(result, label & " " & nextToken, NumStart & num & " ?" & nextToken & "([^a-z]|$)")
                    i += 2
                    Continue While
                ElseIf RamWords.Contains(previous) Then
                    Add(result, label & " GB RAM", RamPattern(num))
                ElseIf DiskWords.Contains(previous) OrElse DiskWords.Contains(nextToken) Then
                    Add(result, label & " GB disco", DiskPattern(num, String.Empty))
                    If DiskWords.Contains(nextToken) Then i += 1
                Else
                    Add(result, label, NumStart & num & "([^0-9]|$)")
                End If
            ElseIf (RamWords.Contains(token) OrElse DiskWords.Contains(token)) AndAlso IsNumber(nextToken) Then
                ' Contesto davanti al numero ("ram 16", "ssd 512"): lo usa il numero al giro successivo.
            ElseIf token.Any(Function(c) Char.IsDigit(c)) Then
                Add(result, token, "(^|[^a-z0-9])" & token & NotNegated & "([^0-9]|$)")
            ElseIf token.Length >= 3 AndAlso Not StopWords.Contains(token) AndAlso Not InchWords.Contains(token) Then
                Add(result, token, token & NotNegated)
            End If
            i += 1
        End While
        Return result
    End Function

    Public Shared Function Evaluate(ByVal requirements As List(Of KeepStoreGuideRequirement), ByVal descrizione1 As String, ByVal descrizione2 As String, ByVal tcId As Integer) As List(Of Dictionary(Of String, Object))
        Dim output As New List(Of Dictionary(Of String, Object))()
        If requirements Is Nothing Then Return output
        Dim d1 As String = If(descrizione1, String.Empty)
        Dim d2 As String = If(descrizione2, String.Empty)
        For Each requirement As KeepStoreGuideRequirement In requirements
            Dim status As String = "missing", field As String = String.Empty, excerpt As String = String.Empty
            Dim hit As Match = Find(requirement.Pattern, d1)
            If hit IsNot Nothing Then
                status = "found" : field = "Descrizione1" : excerpt = Around(d1, hit)
            Else
                hit = Find(requirement.Pattern, d2)
                If hit IsNot Nothing Then
                    ' Le descrizioni sono dell'articolo, non della variante: per una variante la prova resta da verificare.
                    status = If(tcId > 0, "ambiguous", "found") : field = "Descrizione2" : excerpt = Around(d2, hit)
                End If
            End If
            output.Add(New Dictionary(Of String, Object) From {{"label", requirement.Label}, {"status", status}, {"field", field}, {"excerpt", excerpt}})
        Next
        Return output
    End Function

    ' Testo confrontato in SQL: deve restare lo stesso di Evaluate (minuscole, Descrizione1 e Descrizione2 complete).
    Public Shared Function SqlText(ByVal tableAlias As String) As String
        Return "LOWER(CONCAT_WS(' ', COALESCE(" & tableAlias & ".Descrizione1,''), COALESCE(" & tableAlias & ".Descrizione2,'')))"
    End Function

    Private Shared Sub Add(ByVal target As List(Of KeepStoreGuideRequirement), ByVal label As String, ByVal pattern As String)
        If target.Count >= MaxRequirements Then Return
        If target.Any(Function(item) item.Label = label) Then Return
        target.Add(New KeepStoreGuideRequirement With {.Label = label, .Pattern = pattern})
    End Sub

    Private Shared Function Tokenize(ByVal query As String) As List(Of String)
        Dim text As String = If(query, String.Empty).ToLowerInvariant().Normalize(NormalizationForm.FormD)
        text = Regex.Replace(text, "[\u0300-\u036f]", String.Empty)
        text = text.Replace("''", """").Replace(Convert.ToChar(&H201D).ToString(), """").Replace(Convert.ToChar(&H2033).ToString(), """")
        If text.Length > 120 Then text = text.Substring(0, 120)
        Dim tokens As New List(Of String)()
        For Each m As Match In Regex.Matches(text, "[0-9]+(?:[.,][0-9]+)?|[a-z][a-z0-9]*|""")
            tokens.Add(m.Value)
        Next
        Return tokens
    End Function

    Private Shared Function IsNumber(ByVal token As String) As Boolean
        Return token.Length > 0 AndAlso Char.IsDigit(token(0))
    End Function

    ' "16" -> 16([.,]0+)?  "15,6" -> 15[.,]60*  (15.60 e 15,6 sono lo stesso valore).
    Private Shared Function NumberPattern(ByVal token As String) As String
        Dim parts As String() = token.Split(New Char() {"."c, ","c})
        Dim whole As String = parts(0).TrimStart("0"c)
        If whole.Length = 0 Then whole = "0"
        If parts.Length = 1 Then Return whole & "([.,]0+)?"
        Dim decimals As String = parts(1).TrimEnd("0"c)
        If decimals.Length = 0 Then Return whole & "([.,]0+)?"
        Return whole & "[.,]" & decimals & "0*"
    End Function

    Private Shared Function CapacityUnit(ByVal token As String) As String
        Select Case token
            Case "gb", "giga" : Return "gb"
            Case "tb", "tera" : Return "tb"
            Case "mb" : Return "mb"
        End Select
        Return String.Empty
    End Function

    Private Shared Function UnitAlternatives(ByVal unit As String) As String
        Select Case unit
            Case "gb" : Return "gb|giga"
            Case "tb" : Return "tb|tera"
        End Select
        Return unit
    End Function

    Private Shared Function RamPattern(ByVal num As String) As String
        Return "(ram|memoria)[^0-9a-z]{0,4}" & num & "( ?(gb|giga))?([^0-9a-z]|$)" &
            "|" & NumStart & num & " ?(gb|giga) ?(di )?(ddr[0-9]?l?|ram|memoria)" &
            "|ddr[0-9]?l?[^0-9a-z]{0,3}" & num & " ?(gb|giga)([^0-9a-z]|$)"
    End Function

    Private Shared Function DiskPattern(ByVal num As String, ByVal unit As String) As String
        Dim units As String = If(unit = String.Empty, "gb|tb", UnitAlternatives(unit))
        Dim unitPart As String = If(unit = String.Empty, "( ?(" & units & "))?", " ?(" & units & ")")
        Return "(ssd|hdd|disco|dischi|storage|nvme)[^0-9a-z]{0,4}(ssd ?|hdd ?)?" & num & unitPart & "([^0-9a-z]|$)" &
            "|" & NumStart & num & " ?(" & units & ") ?(ssd|hdd|nvme|m[.]2|emmc)"
    End Function

    Private Shared Function Find(ByVal pattern As String, ByVal source As String) As Match
        If String.IsNullOrEmpty(source) Then Return Nothing
        Try
            Dim m As Match = Regex.Match(source.ToLowerInvariant(), pattern, RegexOptions.CultureInvariant, MatchTimeout)
            Return If(m.Success, m, Nothing)
        Catch ex As RegexMatchTimeoutException
            Return Nothing
        End Try
    End Function

    Private Shared Function Around(ByVal source As String, ByVal hit As Match) As String
        If source.ToLowerInvariant().Length <> source.Length Then source = source.ToLowerInvariant()
        Dim start As Integer = Math.Min(source.Length, Math.Max(0, hit.Index - 20))
        ' L'estratto parte da inizio parola, mai a meta ("fica Integrata").
        If start > 0 AndAlso start < hit.Index AndAlso Char.IsLetterOrDigit(source(start - 1)) Then
            Dim space As Integer = source.IndexOf(" "c, start, hit.Index - start)
            start = If(space >= 0, space + 1, hit.Index)
        End If
        Dim length As Integer = Math.Min(source.Length - start, hit.Length + 40)
        Dim piece As String = Regex.Replace(source.Substring(start, length), "<[^>]*>?", " ")
        piece = Regex.Replace(WebUtility.HtmlDecode(piece), "\s+", " ").Trim()
        If piece.Length > MaxExcerpt Then piece = piece.Substring(0, MaxExcerpt).Trim()
        Return piece
    End Function
End Class
