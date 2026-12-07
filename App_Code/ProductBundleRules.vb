Imports System
Imports System.Collections.Generic

' PDP-BUNDLE-SIMILAR-1A (07/12/2026) - regole di "Spesso acquistati insieme" nella scheda prodotto.
' Decisioni del PO: solo articoli da abbinare, non alternative; prima gli abbinamenti scritti a mano (correlati, compatibili e
' collegati del gestionale), poi quelli automatici senza articoli dello stesso tipo del prodotto; restano i colori diversi della
' stessa serie (toner e cartucce). Il gruppo ha al massimo 4 articoli, il prodotto compreso, tutti acquistabili.
Public NotInheritable Class ProductBundleRules
    Public Const MaxItems As Integer = 4

    Private Sub New()
    End Sub

    ' Stesso tipo: stesso articolo (anche un'altra variante), tipologie uguali, oppure, se una delle due tipologie manca, stessa
    ' categoria.
    Public Shared Function IsSameType(currentId As Integer, currentTipologia As Integer, currentCategory As Integer,
                                      candidateId As Integer, candidateTipologia As Integer, candidateCategory As Integer) As Boolean
        If candidateId = currentId Then Return True
        If currentTipologia > 0 AndAlso candidateTipologia > 0 Then Return candidateTipologia = currentTipologia
        Return currentCategory > 0 AndAlso candidateCategory = currentCategory
    End Function

    ' Un articolo trovato in automatico entra nel gruppo se non e dello stesso tipo, oppure se e un altro colore della stessa
    ' serie (tutti e due con un colore riconosciuto, colori diversi, almeno una sigla di codice o descrizione in comune).
    ' Senza tipologia ne categoria del prodotto non si puo dire che cosa sia un'alternativa: nessun automatico.
    Public Shared Function IsAutomaticAllowed(currentId As Integer, currentTipologia As Integer, currentCategory As Integer, currentColor As String,
                                              candidateId As Integer, candidateTipologia As Integer, candidateCategory As Integer, candidateColor As String,
                                              sharesSeriesToken As Boolean) As Boolean
        If currentTipologia <= 0 AndAlso currentCategory <= 0 Then Return False
        If candidateId = currentId Then Return False
        If Not IsSameType(currentId, currentTipologia, currentCategory, candidateId, candidateTipologia, candidateCategory) Then Return True
        Return IsOtherColorOfSeries(currentColor, candidateColor, sharesSeriesToken)
    End Function

    Public Shared Function IsOtherColorOfSeries(currentColor As String, candidateColor As String, sharesSeriesToken As Boolean) As Boolean
        If Not sharesSeriesToken Then Return False
        If String.IsNullOrWhiteSpace(currentColor) OrElse String.IsNullOrWhiteSpace(candidateColor) Then Return False
        Return Not String.Equals(currentColor.Trim(), candidateColor.Trim(), StringComparison.OrdinalIgnoreCase)
    End Function

    ' Composizione: il prodotto (se non e acquistabile, nessun gruppo), poi le liste scritte a mano nell'ordine dato, poi quelle
    ' automatiche ammesse; ogni articolo una volta sola (chiave), solo se acquistabile, fino a MaxItems.
    Public Shared Function Compose(Of T As Class)(current As T,
                                                  explicitLists As IEnumerable(Of IEnumerable(Of T)),
                                                  automaticLists As IEnumerable(Of IEnumerable(Of T)),
                                                  keyOf As Func(Of T, String),
                                                  isPurchasable As Func(Of T, Boolean),
                                                  isAutomaticAllowed As Func(Of T, Boolean)) As List(Of T)
        Dim result As New List(Of T)()
        If current Is Nothing OrElse Not isPurchasable(current) Then Return result
        Dim seen As New HashSet(Of String)(StringComparer.OrdinalIgnoreCase)
        result.Add(current)
        Dim currentKey As String = keyOf(current)
        If Not String.IsNullOrEmpty(currentKey) Then seen.Add(currentKey)
        AddLists(result, seen, explicitLists, keyOf, isPurchasable, Nothing)
        AddLists(result, seen, automaticLists, keyOf, isPurchasable, isAutomaticAllowed)
        Return result
    End Function

    Private Shared Sub AddLists(Of T As Class)(result As List(Of T), seen As HashSet(Of String), lists As IEnumerable(Of IEnumerable(Of T)),
                                             keyOf As Func(Of T, String), isPurchasable As Func(Of T, Boolean), allowed As Func(Of T, Boolean))
        If lists Is Nothing Then Return
        For Each source As IEnumerable(Of T) In lists
            If source Is Nothing Then Continue For
            For Each item As T In source
                If result.Count >= MaxItems Then Return
                If item Is Nothing Then Continue For
                If allowed IsNot Nothing AndAlso Not allowed(item) Then Continue For
                If Not isPurchasable(item) Then Continue For
                AddItem(result, seen, item, keyOf)
            Next
        Next
    End Sub

    Private Shared Sub AddItem(Of T As Class)(result As List(Of T), seen As HashSet(Of String), item As T, keyOf As Func(Of T, String))
        Dim key As String = keyOf(item)
        If String.IsNullOrEmpty(key) OrElse seen.Contains(key) Then Return
        seen.Add(key)
        result.Add(item)
    End Sub
End Class
