Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Linq
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web

' HOME-TOP-SEARCH-2A: chiavi della ricerca in alto (search_suggest.aspx, ramo comune a marketplace) e della pagina dei risultati
' (articoli.aspx, ordine per rilevanza), e forme delle parole condivise con la guida. Il prodotto chiesto viene prima degli accessori
' che lo citano ("PELLICOLA ... PER NOTEBOOK"). Chiavi separate, mai un premio sommato al punteggio (un premio non supera una fascia).
'   ExactId  = 1 se codice o EAN sono uguali alla richiesta (resta primo anche contro un titolo che inizia con il codice);
'   IdTier   = 1 se codice o EAN sono uguali, iniziano con la richiesta o la contengono come parola;
'   Coverage = quante parole della richiesta (mai sinonimi) hanno una forma all'inizio di una parola di marchio + titolo;
'   HeadRank = 2 se il titolo e la frase o inizia con frase + spazio, 1 se e o inizia con una forma di una parola + spazio.
' Parole: copia esatta di ExtractTokens di search_suggest (normalizzazione, parole vuote, almeno 2 caratteri, al massimo 8).
' Forme: la parola e, se finisce in i/e e ha piu di 4 lettere, radice + a/e/i/o ("stampante" -> "stampanti", "cuffie" -> "cuffia").
' Valori sempre parametri, tramite l'adattatore bind (search_suggest "@nome", articoli "?nome"); LIKE protetto da EscapeLike.
Public NotInheritable Class KeepStoreSearchHeadRank

    Private Shared ReadOnly StopWords As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase) From {"il", "la", "lo", "le", "gli", "un", "una", "uno", "di", "da", "a", "e", "o", "in", "con", "per", "del", "della", "dello", "dei", "degli", "prodotto", "prodotti", "cerca", "cerco", "trova", "voglio", "serve", "servono", "mi", "hai", "avete", "buon", "buona", "economico", "economica"}

    Private Sub New()
    End Sub

    Public Shared Function NormalizeText(ByVal value As String) As String
        If value Is Nothing Then Return String.Empty
        Dim text As String = If(HttpUtility.HtmlDecode(value), String.Empty).Trim()
        text = Regex.Replace(text, "\s+", " ").Trim()
        If text.Length > 80 Then text = text.Substring(0, 80).Trim()
        text = text.ToLowerInvariant().Normalize(NormalizationForm.FormD)
        text = Regex.Replace(text, "[\u0300-\u036f]", String.Empty)
        text = Regex.Replace(text, "[^a-z0-9]+", " ").Trim()
        Return Regex.Replace(text, "\s+", " ").Trim()
    End Function

    Public Shared Function Tokens(ByVal value As String) As List(Of String)
        Return NormalizeText(value).Split(" "c).Select(Function(t) t.Trim()).Where(Function(t) t.Length >= 2 AndAlso Not StopWords.Contains(t)).Distinct(StringComparer.OrdinalIgnoreCase).Take(8).ToList()
    End Function

    Public Shared Function Forms(ByVal word As String) As List(Of String)
        Dim result As New List(Of String)()
        Dim token As String = NormalizeText(word)
        If token.Length = 0 Then Return result
        result.Add(token)
        If token.Length > 4 AndAlso (token.EndsWith("i", StringComparison.Ordinal) OrElse token.EndsWith("e", StringComparison.Ordinal)) Then
            Dim stem As String = token.Substring(0, token.Length - 1)
            For Each ending As String In New String() {"a", "e", "i", "o"}
                If Not result.Contains(stem & ending) Then result.Add(stem & ending)
            Next
        End If
        Return result
    End Function

    ' CATALOG-SEARCH-MATCH-1A: forme di una parola per la condizione "tutte le parole" della pagina dei risultati: la parola e, se ha
    ' almeno 5 lettere e finisce in vocale, radice + a/e/i/o ("tastiera" -> "tastiere", "esterno" -> "esterni"). Forms resta invariata.
    Public Shared Function WordForms(ByVal word As String) As List(Of String)
        Dim result As New List(Of String)()
        Dim token As String = NormalizeText(word)
        If token.Length = 0 Then Return result
        result.Add(token)
        If token.Length >= 5 AndAlso "aeio".IndexOf(token(token.Length - 1)) >= 0 Then
            Dim stem As String = token.Substring(0, token.Length - 1)
            For Each ending As String In New String() {"a", "e", "i", "o"}
                If Not result.Contains(stem & ending) Then result.Add(stem & ending)
            Next
        End If
        Return result
    End Function

    Public Shared Function EscapeLike(ByVal value As String) As String
        Return Convert.ToString(value).Replace("\", "\\").Replace("%", "\%").Replace("_", "\_")
    End Function

    ' Colonne ", ... AS <prefix>ExactId, ... AS <prefix>IdTier, ... AS <prefix>Coverage, ... AS <prefix>HeadRank" da aggiungere alla SELECT.
    ' codeSql, eanSql, brandSql, titleSql sono nomi di colonna fissi del chiamante, mai testo del cliente.
    Public Shared Function Projection(ByVal codeSql As String, ByVal eanSql As String, ByVal brandSql As String, ByVal titleSql As String,
                                      ByVal phrase As String, ByVal words As IList(Of String), ByVal prefix As String,
                                      ByVal bind As Func(Of String, String, String)) As String
        Dim p As String = Regex.Replace(If(phrase, String.Empty), "\s+", " ").Trim().ToLowerInvariant()
        Dim names As String() = {prefix & "ExactId", prefix & "IdTier", prefix & "Coverage", prefix & "HeadRank"}
        If p.Length = 0 Then Return ", 0 AS " & String.Join(", 0 AS ", names) & " "

        Dim code As String = "LOWER(TRIM(COALESCE(" & codeSql & ",'')))"
        Dim ean As String = "LOWER(TRIM(COALESCE(" & eanSql & ",'')))"
        Dim title As String = "LOWER(TRIM(COALESCE(" & titleSql & ",'')))"
        Dim spacedBrandTitle As String = "LOWER(CONCAT(' ', COALESCE(" & brandSql & ",''), ' ', COALESCE(" & titleSql & ",'')))"
        Dim exact As String = bind("hkExact", p)
        Dim codePrefix As String = bind("hkPrefix", EscapeLike(p) & "%")
        Dim asWord As String = bind("hkWord", "% " & EscapeLike(p) & "%")
        Dim headPhrase As String = bind("hkHead", EscapeLike(p) & " %")

        Dim coverage As New List(Of String)()
        Dim headWord As New StringBuilder("1=0")
        Dim wordList As List(Of String) = If(words, New List(Of String)()).Where(Function(w) Not String.IsNullOrWhiteSpace(w)).ToList()
        For wordIndex As Integer = 0 To wordList.Count - 1
            Dim anyForm As New StringBuilder("1=0")
            Dim formList As List(Of String) = Forms(wordList(wordIndex))
            For formIndex As Integer = 0 To formList.Count - 1
                Dim n As String = wordIndex.ToString(CultureInfo.InvariantCulture) & "_" & formIndex.ToString(CultureInfo.InvariantCulture)
                Dim form As String = formList(formIndex)
                anyForm.Append(" OR ").Append(spacedBrandTitle).Append(" LIKE ").Append(bind("hkCov" & n, "% " & EscapeLike(form) & "%"))
                headWord.Append(" OR ").Append(title).Append(" = ").Append(bind("hkForm" & n, form))
                headWord.Append(" OR ").Append(title).Append(" LIKE ").Append(bind("hkFormHead" & n, EscapeLike(form) & " %"))
            Next
            coverage.Add("(CASE WHEN " & anyForm.ToString() & " THEN 1 ELSE 0 END)")
        Next

        Dim sb As New StringBuilder()
        sb.Append(", (CASE WHEN ").Append(code).Append(" = ").Append(exact).Append(" OR ").Append(ean).Append(" = ").Append(exact)
        sb.Append(" THEN 1 ELSE 0 END) AS ").Append(names(0))
        sb.Append(", (CASE WHEN ").Append(code).Append(" = ").Append(exact).Append(" OR ").Append(ean).Append(" = ").Append(exact)
        sb.Append(" OR ").Append(code).Append(" LIKE ").Append(codePrefix).Append(" OR LOWER(CONCAT(' ', COALESCE(").Append(codeSql).Append(",''))) LIKE ").Append(asWord)
        sb.Append(" OR ").Append(ean).Append(" LIKE ").Append(codePrefix).Append(" OR LOWER(CONCAT(' ', COALESCE(").Append(eanSql).Append(",''))) LIKE ").Append(asWord)
        sb.Append(" THEN 1 ELSE 0 END) AS ").Append(names(1))
        sb.Append(", (").Append(If(coverage.Count = 0, "0", String.Join(" + ", coverage))).Append(") AS ").Append(names(2))
        sb.Append(", (CASE WHEN ").Append(title).Append(" = ").Append(exact).Append(" OR ").Append(title).Append(" LIKE ").Append(headPhrase).Append(" THEN 2 WHEN ")
        sb.Append(headWord.ToString()).Append(" THEN 1 ELSE 0 END) AS ").Append(names(3)).Append(" ")
        Return sb.ToString()
    End Function
End Class
