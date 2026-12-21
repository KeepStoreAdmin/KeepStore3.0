Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports MySql.Data.MySqlClient

' SITE-BANNER-SLOTS-1A (progetto BANNER-UNICO-1A): lettura unica dei banner del sito dalla vista vbannersito, che calcola nel database
' lo stato di ogni banner (Visibile = abilitato e dentro le date). Posizioni: 3 slide della HOME, 4 coppia della HOME, 6 carrello.
' Tre esiti distinti, perche la pagina fa cose diverse: righe (anche zero), vista assente (errore MySQL 1146: database non ancora
' allineato, la pagina legge come prima), errore (nessun banner). La classe non chiude mai la connessione che riceve e non scrive
' nel registro: lo fa la pagina, solo per l'esito "errore". Provata da Tools/Test-HomeBannerSlots.ps1.
Public Enum StorefrontBannerSlotsOutcome
    Rows = 0
    ViewMissing = 1
    Failed = 2
End Enum

Public NotInheritable Class StorefrontBannerSlotsResult
    Public ReadOnly Outcome As StorefrontBannerSlotsOutcome
    Public ReadOnly Rows As DataTable
    Public ReadOnly Failure As Exception

    Public Sub New(ByVal resultOutcome As StorefrontBannerSlotsOutcome, ByVal resultRows As DataTable, ByVal resultFailure As Exception)
        Outcome = resultOutcome
        Rows = If(resultRows, New DataTable())
        Failure = resultFailure
    End Sub
End Class

Public NotInheritable Class StorefrontBannerSlots
    Public Const PositionHomeSlide As Integer = 3
    Public Const PositionHomePair As Integer = 4
    Public Const PositionCart As Integer = 6
    ' Limiti applicati dalla pagina DOPO lo scarto dei banner senza immagine.
    Public Const HomeSlideLimit As Integer = 24
    Public Const HomePairLimit As Integer = 2
    ' SITE-BANNER-DEFAULT-IMAGE-1A: immagine mostrata al posto di quella del banner quando non e caricata (nome vuoto o file assente).
    Public Const HomeSlideDefaultImage As String = "/Public/assets/images/banner/banner-predefinito-1200x560.jpg"
    Public Const HomePairDefaultImage As String = "/Public/assets/images/banner/banner-predefinito-600x300.jpg"
    ' Tetto di lettura per posizione: ogni posizione ha il suo, cosi una posizione piena non toglie righe a un'altra.
    Public Const MaxRowsPerPosition As Integer = 60
    Private Const MissingObjectError As Integer = 1146
    Private Shared ReadOnly AllowedPositions As Integer() = {PositionHomeSlide, PositionHomePair, PositionCart}

    Private Sub New()
    End Sub

    ' Posizioni ammesse, senza doppioni e in ordine: finiscono nel testo della query, quindi solo valori dell'elenco.
    Private Shared Function NormalizePositions(ByVal positions() As Integer) As List(Of Integer)
        If positions Is Nothing OrElse positions.Length = 0 Then Throw New ArgumentException("Nessuna posizione banner richiesta.", "positions")
        Dim result As New List(Of Integer)()
        For Each position As Integer In positions
            If Array.IndexOf(AllowedPositions, position) < 0 Then Throw New ArgumentException("Posizione banner non ammessa.", "positions")
            If Not result.Contains(position) Then result.Add(position)
        Next
        result.Sort()
        Return result
    End Function

    Public Shared Function BuildSql(ByVal ParamArray positions() As Integer) As String
        Dim parts As New List(Of String)()
        For Each position As Integer In NormalizePositions(positions)
            parts.Add("(SELECT ID, Posizione, Ordinamento, Descrizione, Immagine, Sottotitolo, TestoPulsante, Link, Target " &
                      "FROM vbannersito WHERE AziendeId=@companyId AND Visibile=1 AND Posizione=" & position.ToString(CultureInfo.InvariantCulture) & " " &
                      "ORDER BY Ordinamento, ID DESC LIMIT " & MaxRowsPerPosition.ToString(CultureInfo.InvariantCulture) & ")")
        Next
        Return String.Join(" UNION ALL ", parts.ToArray()) & " ORDER BY Posizione, Ordinamento, ID DESC"
    End Function

    ' Azienda non risolta: nessuna query e nessun banner. La connessione si apre solo se e chiusa e resta com'e.
    Public Shared Function Read(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal ParamArray positions() As Integer) As StorefrontBannerSlotsResult
        Dim sql As String = BuildSql(positions)
        If companyId <= 0 Then Return New StorefrontBannerSlotsResult(StorefrontBannerSlotsOutcome.Rows, Nothing, Nothing)
        If connection Is Nothing Then Throw New ArgumentNullException("connection")
        Try
            Using command As New MySqlCommand(sql, connection)
                command.Parameters.AddWithValue("@companyId", companyId)
                If connection.State <> ConnectionState.Open Then connection.Open()
                Using adapter As New MySqlDataAdapter(command)
                    Dim table As New DataTable()
                    adapter.Fill(table)
                    Return New StorefrontBannerSlotsResult(StorefrontBannerSlotsOutcome.Rows, table, Nothing)
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = MissingObjectError
            Return New StorefrontBannerSlotsResult(StorefrontBannerSlotsOutcome.ViewMissing, Nothing, Nothing)
        Catch ex As Exception
            Return New StorefrontBannerSlotsResult(StorefrontBannerSlotsOutcome.Failed, Nothing, ex)
        End Try
    End Function

    Public Shared Function EmptyBannerRows() As DataTable
        Dim table As New DataTable()
        table.Columns.Add("id", GetType(Integer))
        table.Columns.Add("Caption", GetType(String))
        table.Columns.Add("Image", GetType(String))
        table.Columns.Add("LinkUrl", GetType(String))
        table.Columns.Add("Target", GetType(String))
        table.Columns.Add("Description", GetType(String))
        table.Columns.Add("ButtonText", GetType(String))
        Return table
    End Function

    ' Righe di una posizione con i nomi che usa la pagina: Descrizione = titolo, Sottotitolo = testo sotto il titolo,
    ' TestoPulsante = testo del pulsante (vuoto = lo calcola la pagina dal collegamento). L'ordine della lettura resta.
    Public Shared Function ToBannerRows(ByVal source As DataTable, ByVal position As Integer) As DataTable
        Dim result As DataTable = EmptyBannerRows()
        If source Is Nothing OrElse Not source.Columns.Contains("Posizione") Then Return result
        For Each row As DataRow In source.Rows
            If row.IsNull("Posizione") OrElse Convert.ToInt32(row("Posizione"), CultureInfo.InvariantCulture) <> position Then Continue For
            Dim item As DataRow = result.NewRow()
            item("id") = If(row.IsNull("ID"), 0, Convert.ToInt32(row("ID"), CultureInfo.InvariantCulture))
            item("Caption") = Text(row, "Descrizione")
            item("Image") = Text(row, "Immagine").Trim()
            item("LinkUrl") = Text(row, "Link")
            item("Target") = Text(row, "Target")
            item("Description") = Text(row, "Sottotitolo")
            item("ButtonText") = Text(row, "TestoPulsante")
            result.Rows.Add(item)
        Next
        Return result
    End Function

    Private Shared Function Text(ByVal row As DataRow, ByVal columnName As String) As String
        If Not row.Table.Columns.Contains(columnName) OrElse row.IsNull(columnName) Then Return String.Empty
        Return Convert.ToString(row(columnName), CultureInfo.InvariantCulture)
    End Function
End Class
