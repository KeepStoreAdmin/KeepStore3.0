Imports System
Imports System.Text.RegularExpressions

' SITE-CATALOG-BRAND-FACET-1A: query of the brand filter counts of the catalog (articoli.aspx, sdsMarche).
' The brand filter drops its own predicate, so on a brand page (mr=X) it counts the whole catalog of the price list:
' joining the view vsuperarticoli for that was the most expensive query of the site. vsuperarticoli has the same joins and
' the same WHERE as varticolibase on the same articoli row, the other joins are LEFT and its Nlistino is articoli_listini.NListino
' (UNIQUE ArticoliId, NListino): an article of varticolibase has a row of the view for price list X exactly when it has the row of
' articoli_listini. So, ONLY when every other filter is on a varticolibase column (category, typologies, groups, subgroups) and
' there is no promotion or price join, the price list is read from articoli_listini; in every other case the SQL is the previous one.
' Tools/Test-CatalogBrandFacet.ps1 checks routing, SQL text and the same answer on the LAB database.
Public Module CatalogBrandFacetSql

    Private Const MarcheFilter As String = " AND varticolibase.MarcheId in \(([^\)])+\) "
    Private Const FacetHead As String =
        "select `varticolibase`.`MarcheId` AS `MarcheId`,`Marche`.`Descrizione` AS `Descrizione`," &
        "`Marche`.`Ordinamento` AS `Ordinamento`,count(DISTINCT `varticolibase`.`id`) AS `Numero`" &
        " from `varticolibase` join `Marche` on(`varticolibase`.`MarcheId` = `Marche`.`id`) "
    Private Const FacetTail As String =
        " group by `varticolibase`.`MarcheId`, `Marche`.`Descrizione`, `Marche`.`Ordinamento` order by `Marche`.`Ordinamento`, `Marche`.`Descrizione`"
    Private Const ListinoJoin As String =
        " JOIN `articoli_listini` `ks_al` ON `ks_al`.`ArticoliId` = `varticolibase`.`id` AND `ks_al`.`NListino`=?NListino "

    ' The whole residue after "WHERE 1=1 " must be made of these exact fragments (written by articoli.aspx.vb), nothing else.
    Private ReadOnly AdmittedResidue As New Regex(
        "\A(?: AND \(varticolibase\.CategorieId=\?CategorieId\) " &
        "| AND varticolibase\.(?:TipologieId IN \(\?tp\d+(?:,\?tp\d+)*\)|GruppiId IN \(\?gr\d+(?:,\?gr\d+)*\)|SottogruppiId IN \(\?sg\d+(?:,\?sg\d+)*\)) " &
        ")*\z", RegexOptions.CultureInvariant)

    ' where2Body: the facet filter of articoli.aspx.vb before the shared composition (starts with "WHERE 1=1 ").
    Public Function UsesListinoJoin(ByVal where2Body As String,
                                    ByVal promotionFacetJoin As String,
                                    ByVal quantityOneFacetJoin As String) As Boolean
        If Not String.IsNullOrEmpty(promotionFacetJoin) OrElse Not String.IsNullOrEmpty(quantityOneFacetJoin) Then Return False
        If where2Body Is Nothing Then Return False
        Dim body As String = Regex.Replace(where2Body, MarcheFilter, String.Empty, RegexOptions.IgnoreCase)
        If Not body.StartsWith("WHERE 1=1 ", StringComparison.Ordinal) Then Return False
        Return AdmittedResidue.IsMatch(body.Substring("WHERE 1=1 ".Length))
    End Function

    Public Function BuildSelectCommand(ByVal where2Body As String,
                                       ByVal promotionFacetJoin As String,
                                       ByVal quantityOneFacetJoin As String) As String
        If UsesListinoJoin(where2Body, promotionFacetJoin, quantityOneFacetJoin) Then
            Dim body As String = Regex.Replace(where2Body, MarcheFilter, String.Empty, RegexOptions.IgnoreCase)
            Return FacetHead & ListinoJoin & body & FacetTail
        End If
        Dim where2 As String = " LEFT JOIN vsuperarticoli ON vsuperarticoli.Id = varticolibase.id " &
                               promotionFacetJoin & quantityOneFacetJoin & where2Body & " AND Nlistino=?NListino"
        Return FacetHead & Regex.Replace(where2, MarcheFilter, String.Empty, RegexOptions.IgnoreCase) & FacetTail
    End Function

End Module
