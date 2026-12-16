Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization

' SITE-HOME-BESTSELLERS-RANK-1A - classifica "I piu scelti" della HOME tenuta in memoria (StorefrontTenantScopedCache, 10 minuti,
' chiave database + azienda + giorno; ritardo massimo accettato dal PO il 16/12/2026). Contiene SOLO il punteggio commerciale per
' articolo letto da StorefrontSoldUnits.BuildCommercialActivitySql (nessun listino, prezzo, giacenza o utente: si leggono dal vivo).
' Modulo PURO e IMMUTABILE dopo la costruzione (condiviso fra richieste): non apre connessioni.
' Ordine = quello della SQL di prima: CommercialScore DESC, LastCommercialActivity DESC, id DESC (una riga per articolo).
' Il punteggio resta Double come la colonna MySQL (SUM di DOUBLE): convertirlo a intero o Decimal cambierebbe pareggi e scarti.
Public NotInheritable Class StorefrontBestSellerRanking
    Public Const MaxArticles As Integer = 4000

    Private ReadOnly _scores As Dictionary(Of Integer, Double)
    Private ReadOnly _last As Dictionary(Of Integer, Date)
    Private ReadOnly _ids As List(Of Integer)

    ' entries: (ArticoliId, CommercialScore, LastCommercialActivity). Restano solo id >0 e punteggi >0 (come "COALESCE(ca.CommercialScore,0)>0").
    Public Sub New(ByVal entries As IEnumerable(Of Tuple(Of Integer, Double, Date)))
        _scores = New Dictionary(Of Integer, Double)()
        _last = New Dictionary(Of Integer, Date)()
        _ids = New List(Of Integer)()
        If entries Is Nothing Then Return
        For Each e As Tuple(Of Integer, Double, Date) In entries
            If e Is Nothing OrElse e.Item1 <= 0 OrElse Not (e.Item2 > 0R) OrElse _scores.ContainsKey(e.Item1) Then Continue For
            _scores.Add(e.Item1, e.Item2)
            _last.Add(e.Item1, e.Item3)
            _ids.Add(e.Item1)
        Next
        _ids.Sort()
    End Sub

    Public ReadOnly Property Count As Integer
        Get
            Return _ids.Count
        End Get
    End Property

    Public Function Score(ByVal articleId As Integer) As Double
        Dim value As Double = 0R
        If _scores.TryGetValue(articleId, value) Then Return value
        Return 0R
    End Function

    ' Elenco per la clausola IN: tutti gli id della classifica, oppure vuoto se superano max (il chiamante usa il percorso di prima).
    ' Mai troncato: un elenco tagliato cambierebbe il risultato.
    Public Function IdListSql(ByVal max As Integer) As String
        If _ids.Count = 0 OrElse _ids.Count > max Then Return String.Empty
        Return FormatIds(_ids)
    End Function

    Public Shared Function FormatIds(ByVal ids As IEnumerable(Of Integer)) As String
        Dim parts As New List(Of String)()
        If ids IsNot Nothing Then
            For Each id As Integer In ids
                If id > 0 Then parts.Add(id.ToString(CultureInfo.InvariantCulture))
            Next
        End If
        Return String.Join(",", parts.ToArray())
    End Function

    ' Chiave del giorno: la stessa data usata per @commercialStart/@commercialEnd.
    Public Shared Function ExtraKey(ByVal today As Date) As String
        Return today.ToString("yyyyMMdd", CultureInfo.InvariantCulture)
    End Function

    ' Confronto della SQL di prima: punteggio DESC, ultima attivita DESC, id DESC. Negativo = a viene prima.
    Public Shared Function CompareRanked(ByVal scoreA As Double, ByVal lastA As Date, ByVal idA As Integer,
                                         ByVal scoreB As Double, ByVal lastB As Date, ByVal idB As Integer) As Integer
        Dim c As Integer = scoreB.CompareTo(scoreA)
        If c <> 0 Then Return c
        c = lastB.CompareTo(lastA)
        If c <> 0 Then Return c
        Return idB.CompareTo(idA)
    End Function

    ' Gli id idonei ADESSO (vetrina, giacenza, prezzo letti dal vivo), ordinati come la classifica, i primi limit.
    Public Function OrderTop(ByVal eligibleIds As IEnumerable(Of Integer), ByVal limit As Integer) As List(Of Integer)
        Dim picked As New List(Of Integer)()
        If eligibleIds Is Nothing Then Return picked
        Dim seen As New HashSet(Of Integer)()
        For Each id As Integer In eligibleIds
            If _scores.ContainsKey(id) AndAlso seen.Add(id) Then picked.Add(id)
        Next
        picked.Sort(Function(a As Integer, b As Integer) CompareRanked(_scores(a), _last(a), a, _scores(b), _last(b), b))
        If limit > 0 AndAlso picked.Count > limit Then picked.RemoveRange(limit, picked.Count - limit)
        Return picked
    End Function

    ' Righe complete (una per articolo) nell'ordine di topIds, con CommercialScore Double e LastCommercialActivity Date presi dalla
    ' classifica. Le colonne si tipizzano sulla tabella ancora vuota: il percorso onePerArticle restituisce "0 AS CommercialScore" intero.
    ' Un id senza riga (giacenza cambiata fra le due letture) si salta.
    Public Function ApplyRanking(ByVal rows As DataTable, ByVal topIds As IList(Of Integer)) As DataTable
        If rows Is Nothing Then Return Nothing
        Dim result As DataTable = rows.Clone()
        If result.Columns.Contains("CommercialScore") Then result.Columns("CommercialScore").DataType = GetType(Double) Else result.Columns.Add("CommercialScore", GetType(Double))
        If result.Columns.Contains("LastCommercialActivity") Then result.Columns("LastCommercialActivity").DataType = GetType(Date) Else result.Columns.Add("LastCommercialActivity", GetType(Date))
        If topIds Is Nothing OrElse Not rows.Columns.Contains("id") Then Return result
        Dim byId As New Dictionary(Of Integer, DataRow)()
        For Each row As DataRow In rows.Rows
            If row("id") Is DBNull.Value Then Continue For
            Dim id As Integer = Convert.ToInt32(row("id"), CultureInfo.InvariantCulture)
            If Not byId.ContainsKey(id) Then byId.Add(id, row)
        Next
        For Each id As Integer In topIds
            Dim source As DataRow = Nothing
            If Not _scores.ContainsKey(id) OrElse Not byId.TryGetValue(id, source) Then Continue For
            Dim target As DataRow = result.NewRow()
            For Each col As DataColumn In rows.Columns
                If col.ColumnName = "CommercialScore" OrElse col.ColumnName = "LastCommercialActivity" Then Continue For
                target(col.ColumnName) = source(col)
            Next
            target("CommercialScore") = _scores(id)
            target("LastCommercialActivity") = _last(id)
            result.Rows.Add(target)
        Next
        Return result
    End Function
End Class
