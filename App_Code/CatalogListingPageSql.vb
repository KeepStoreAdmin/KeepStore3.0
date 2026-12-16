Imports System
Imports System.Text.RegularExpressions

' SITE-CATALOG-LIST-PAGING-1A: the catalog listing reads full rows only for the page on screen.
' One statement, one snapshot: ks_keys applies the same FROM, joins, price list and filters as the full listing,
' picks the same row per article (CatalogRowRank=1) and numbers the articles with the listing's own ORDER BY.
' The outer query returns one row per article in that order (so the DataPager total is unchanged) and joins the
' full columns only for positions ?ksPageFirst..?ksPageLast; every other row is NULL and is never bound by the ListView,
' which slices the same window. Nothing here when the input is not the expected shape: the caller keeps the full SQL.
Public NotInheritable Class CatalogListingPageSql
    Private Const RankFrom As String = " AS CatalogRowRank FROM "
    Private Shared ReadOnly FinalIdKey As New Regex("(^|[\s,(])id(\s+(ASC|DESC))?\s*$", RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)

    Private Sub New()
    End Sub

    Public Shared Function Build(ByVal fullSelectSql As String, ByVal keysSelectSql As String,
                                 ByVal whereSql As String, ByVal sortSql As String) As String
        If String.IsNullOrEmpty(fullSelectSql) OrElse String.IsNullOrEmpty(keysSelectSql) OrElse String.IsNullOrEmpty(sortSql) Then Return Nothing
        Dim rankAt As Integer = fullSelectSql.IndexOf(RankFrom, StringComparison.Ordinal)
        If rankAt < 0 OrElse fullSelectSql.IndexOf(RankFrom, rankAt + 1, StringComparison.Ordinal) >= 0 Then Return Nothing
        If Not keysSelectSql.EndsWith("AS CatalogRowRank", StringComparison.Ordinal) Then Return Nothing
        If Not sortSql.StartsWith(" ORDER BY ", StringComparison.Ordinal) Then Return Nothing

        Dim fromSql As String = fullSelectSql.Substring(rankAt + " AS CatalogRowRank".Length)
        Dim whereFull As String = " WHERE Nlistino=?NListino " & If(whereSql, String.Empty)
        Dim orderKeys As String = sortSql.Substring(" ORDER BY ".Length)

        Return "WITH ks_keys AS (SELECT catalog.id, ROW_NUMBER() OVER (ORDER BY " & orderKeys & ") AS CatalogPos" &
               " FROM (" & keysSelectSql & fromSql & whereFull & ") catalog WHERE catalog.CatalogRowRank=1)" &
               " SELECT ks_page.* FROM ks_keys LEFT JOIN (SELECT catalog.* FROM (" & fullSelectSql & whereFull &
               " AND vsuperarticoli.id IN (SELECT ks_win.id FROM ks_keys ks_win WHERE ks_win.CatalogPos BETWEEN ?ksPageFirst AND ?ksPageLast)" &
               ") catalog WHERE catalog.CatalogRowRank=1) ks_page ON ks_page.id=ks_keys.id ORDER BY ks_keys.CatalogPos"
    End Function

    ' 1-based positions of the rows the ListView will bind; Nothing when there is no valid window (full SQL instead).
    Public Shared Function Window(ByVal startRowIndex As Long, ByVal maximumRows As Long) As Long()
        If startRowIndex < 0 OrElse maximumRows <= 0 Then Return Nothing
        Return New Long() {startRowIndex + 1L, startRowIndex + maximumRows}
    End Function

    ' Equal keys get a fixed order (id last, after any variant keys), so pages never repeat or skip an article.
    Public Shared Function AppendIdTieBreak(ByVal sortSql As String) As String
        If String.IsNullOrWhiteSpace(sortSql) Then Return sortSql
        If FinalIdKey.IsMatch(sortSql) Then Return sortSql
        Return sortSql & ", id DESC"
    End Function
End Class
