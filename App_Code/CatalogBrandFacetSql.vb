Imports System
Imports System.Text.RegularExpressions

' SITE-CATALOG-BRAND-FACET-1A: query of the brand filter counts of the catalog (articoli.aspx, sdsMarche).
' SITE-CATALOG-FACET-LISTINO-1A: the same rule for the typologies, groups and subgroups counts (sdsTipologie, sdsGruppo,
' sdsSottogruppo) and the sector filter admitted. Each facet drops its own predicate; joining the view vsuperarticoli only to read the
' price list was the most expensive part of these queries. vsuperarticoli has the same joins and the same WHERE as varticolibase on the
' same articoli row, the other joins are LEFT, its Nlistino is articoli_listini.NListino (UNIQUE ArticoliId, NListino) and its SettoriId
' is articoli.SettoriId like in varticolibase: an article of varticolibase has a row of the view for price list X exactly when it has the
' row of articoli_listini. So, ONLY when every other filter is the sector or a varticolibase column (category, brands, typologies, groups,
' subgroups) and there is no promotion or price join, the price list is read from articoli_listini and the sector from varticolibase;
' in every other case the SQL is the previous one, byte for byte. COUNT(DISTINCT id), MIN(context) and COUNT(*) OVER (homonyms) do not
' depend on how many view rows an article has. Tools/Test-CatalogBrandFacet.ps1 and Tools/Test-CatalogFacetListino.ps1 check routing,
' SQL text and the same answer on the LAB database.
Public Module CatalogBrandFacetSql

    Private Const MarcheFilter As String = " AND varticolibase.MarcheId in \(([^\)])+\) "
    Private Const FacetHead As String =
        "select `varticolibase`.`MarcheId` AS `MarcheId`,`Marche`.`Descrizione` AS `Descrizione`," &
        "`Marche`.`Ordinamento` AS `Ordinamento`,count(DISTINCT `varticolibase`.`id`) AS `Numero`" &
        " from `varticolibase` join `Marche` on(`varticolibase`.`MarcheId` = `Marche`.`id`) "
    ' CATALOG-FILTERS-LAYOUT-1A: valori ordinati per numero di articoli (i piu frequenti prima), poi nome e id per i pari merito.
    Private Const FacetTail As String =
        " group by `varticolibase`.`MarcheId`, `Marche`.`Descrizione`, `Marche`.`Ordinamento` order by `Numero` DESC, `Marche`.`Descrizione`, `varticolibase`.`MarcheId`"
    Private Const ListinoJoin As String =
        " JOIN `articoli_listini` `ks_al` ON `ks_al`.`ArticoliId` = `varticolibase`.`id` AND `ks_al`.`NListino`=?NListino "
    Private Const SettoreView As String = " AND (vsuperarticoli.SettoriId=?SettoriId) "
    Private Const SettoreBase As String = " AND (varticolibase.SettoriId=?SettoriId) "

    Private Const TipologieFilter As String = " AND varticolibase.TipologieId in \(([^\)])+\) "
    Private Const TipologieHead As String =
        "select `varticolibase`.`TipologieId` AS `TipologieId`,`tipologie`.`Descrizione` AS `Descrizione`," &
        "`tipologie`.`Ordinamento` AS `Ordinamento`,count(DISTINCT `varticolibase`.`id`) AS `Numero`," &
        "MIN(`ks_contesto`.`Descrizione`) AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `tipologie`.`Descrizione`) AS `OmonimiNumero`" &
        " from `varticolibase` join `tipologie` on(`varticolibase`.`TipologieId` = `tipologie`.`id`) " &
        " LEFT JOIN `categorie` `ks_contesto` ON `ks_contesto`.`id` = `tipologie`.`CategorieId` "
    ' CATALOG-FACET-TYPE-ORDER-1A (PO 24/12/2026, "confermo ordine manuale"): il Tipo di prodotto segue l'Ordinamento del gestionale;
    ' NULL, 0 e negativi valgono "senza ordine" e vanno in fondo, per numero di articoli. A pari Ordinamento prima i piu frequenti.
    Private Const TipologieTail As String =
        " group by `varticolibase`.`TipologieId`, `tipologie`.`Descrizione`, `tipologie`.`Ordinamento` order by CASE WHEN `tipologie`.`Ordinamento`>0 THEN 0 ELSE 1 END, CASE WHEN `tipologie`.`Ordinamento`>0 THEN `tipologie`.`Ordinamento` ELSE 0 END, `Numero` DESC, `tipologie`.`Descrizione`, `varticolibase`.`TipologieId`"

    Private Const GruppiFilter As String = " AND varticolibase.GruppiId in \(([^\)])+\) "
    Private Const GruppiHead As String =
        "select `varticolibase`.`GruppiId` AS `GruppiId`," &
        "`Gruppi`.`Descrizione` AS `Descrizione`,`Gruppi`.`Ordinamento` AS `Ordinamento`," &
        "count(DISTINCT `varticolibase`.`id`) AS `Numero`," &
        "MIN(`ks_contesto`.`Descrizione`) AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `Gruppi`.`Descrizione`) AS `OmonimiNumero`" &
        " from `varticolibase` join `Gruppi` on(`varticolibase`.`GruppiId` = `Gruppi`.`id`) " &
        " LEFT JOIN `tipologie` `ks_contesto` ON `ks_contesto`.`id` = `Gruppi`.`IdPadre` "
    Private Const GruppiTail As String =
        " group by `varticolibase`.`GruppiId`, `Gruppi`.`Descrizione`, `Gruppi`.`Ordinamento` order by `Numero` DESC, `Gruppi`.`Descrizione`, `varticolibase`.`GruppiId`"

    Private Const SottogruppiFilter As String = " AND varticolibase.SottogruppiId in \(([^\)])+\) "
    Private Const SottogruppiHead As String =
        "select `varticolibase`.`SottoGruppiId` AS `SottoGruppiId`," &
        "`SottoGruppi`.`Descrizione` AS `Descrizione`,`SottoGruppi`.`Ordinamento` AS `Ordinamento`," &
        "count(DISTINCT `varticolibase`.`id`) AS `Numero`," &
        "MIN(`ks_contesto`.`Descrizione`) AS `ContestoDescrizione`,COUNT(*) OVER (PARTITION BY `SottoGruppi`.`Descrizione`) AS `OmonimiNumero`" &
        " from `varticolibase` join `SottoGruppi` on(`varticolibase`.`SottoGruppiId` = `SottoGruppi`.`id`) " &
        " LEFT JOIN `Gruppi` `ks_contesto` ON `ks_contesto`.`id` = `SottoGruppi`.`IdPadre` "
    Private Const SottogruppiTail As String =
        " group by `varticolibase`.`SottoGruppiId`, `SottoGruppi`.`Descrizione`, `SottoGruppi`.`Ordinamento` order by `Numero` DESC, `SottoGruppi`.`Descrizione`, `varticolibase`.`SottoGruppiId`"

    ' The whole residue after "WHERE 1=1 " must be made of these exact fragments (written by articoli.aspx.vb), nothing else.
    Private ReadOnly AdmittedResidue As New Regex(
        "\A(?: AND \(varticolibase\.CategorieId=\?CategorieId\) " &
        "| AND \(vsuperarticoli\.SettoriId=\?SettoriId\) " &
        "| AND varticolibase\.(?:MarcheId IN \(\?mr\d+(?:,\?mr\d+)*\)|TipologieId IN \(\?tp\d+(?:,\?tp\d+)*\)|GruppiId IN \(\?gr\d+(?:,\?gr\d+)*\)|SottogruppiId IN \(\?sg\d+(?:,\?sg\d+)*\)) " &
        ")*\z", RegexOptions.CultureInvariant)

    ' SITE-CATALOG-FACET-CACHE-1A: seconds a facet answer stays in the ASP.NET cache (absolute; 0 would mean "never expires").
    Public Const CacheSeconds As Integer = 120

    ' SITE-CATALOG-FACET-CACHE-1A: only the fast path (articoli_listini join) is cached. Its SQL is made of constants and the admitted
    ' residue (category, sector, brands, typologies, groups, subgroups): no search, stock, refurbished, offer, free shipping date,
    ' price or promotion, so the cache key of SqlDataSource (connection + SQL + parameters) identifies the answer exactly.
    Public Function IsCacheableCommand(ByVal selectCommand As String) As Boolean
        Return selectCommand IsNot Nothing AndAlso selectCommand.Contains(ListinoJoin)
    End Function

    ' True when the command uses the parameter (?Name or @Name not followed by a name character); case is ignored like the connector.
    Public Function UsesParameter(ByVal commandText As String, ByVal name As String) As Boolean
        If String.IsNullOrEmpty(commandText) OrElse String.IsNullOrEmpty(name) Then Return False
        Return Regex.IsMatch(commandText, "[?@]" & Regex.Escape(name) & "(?![0-9A-Za-z_])", RegexOptions.IgnoreCase Or RegexOptions.CultureInvariant)
    End Function

    ' where2Body: the facet filter of articoli.aspx.vb before the shared composition (starts with "WHERE 1=1 ").
    Public Function UsesListinoJoin(ByVal where2Body As String,
                                    ByVal promotionFacetJoin As String,
                                    ByVal quantityOneFacetJoin As String) As Boolean
        Return UsesListinoJoinFor(MarcheFilter, where2Body, promotionFacetJoin, quantityOneFacetJoin)
    End Function

    Private Function UsesListinoJoinFor(ByVal ownFilter As String,
                                        ByVal where2Body As String,
                                        ByVal promotionFacetJoin As String,
                                        ByVal quantityOneFacetJoin As String) As Boolean
        If Not String.IsNullOrEmpty(promotionFacetJoin) OrElse Not String.IsNullOrEmpty(quantityOneFacetJoin) Then Return False
        If where2Body Is Nothing Then Return False
        Dim body As String = Regex.Replace(where2Body, ownFilter, String.Empty, RegexOptions.IgnoreCase)
        If Not body.StartsWith("WHERE 1=1 ", StringComparison.Ordinal) Then Return False
        Return AdmittedResidue.IsMatch(body.Substring("WHERE 1=1 ".Length))
    End Function

    Public Function BuildSelectCommand(ByVal where2Body As String,
                                       ByVal promotionFacetJoin As String,
                                       ByVal quantityOneFacetJoin As String) As String
        Return BuildFacet(FacetHead, MarcheFilter, FacetTail, where2Body, promotionFacetJoin, quantityOneFacetJoin)
    End Function

    Public Function BuildTipologieCommand(ByVal where2Body As String,
                                          ByVal promotionFacetJoin As String,
                                          ByVal quantityOneFacetJoin As String) As String
        Return BuildFacet(TipologieHead, TipologieFilter, TipologieTail, where2Body, promotionFacetJoin, quantityOneFacetJoin)
    End Function

    Public Function BuildGruppiCommand(ByVal where2Body As String,
                                       ByVal promotionFacetJoin As String,
                                       ByVal quantityOneFacetJoin As String) As String
        Return BuildFacet(GruppiHead, GruppiFilter, GruppiTail, where2Body, promotionFacetJoin, quantityOneFacetJoin)
    End Function

    Public Function BuildSottogruppiCommand(ByVal where2Body As String,
                                            ByVal promotionFacetJoin As String,
                                            ByVal quantityOneFacetJoin As String) As String
        Return BuildFacet(SottogruppiHead, SottogruppiFilter, SottogruppiTail, where2Body, promotionFacetJoin, quantityOneFacetJoin)
    End Function

    Private Function BuildFacet(ByVal head As String, ByVal ownFilter As String, ByVal tail As String,
                                ByVal where2Body As String,
                                ByVal promotionFacetJoin As String,
                                ByVal quantityOneFacetJoin As String) As String
        If UsesListinoJoinFor(ownFilter, where2Body, promotionFacetJoin, quantityOneFacetJoin) Then
            Dim body As String = Regex.Replace(where2Body, ownFilter, String.Empty, RegexOptions.IgnoreCase)
            Return head & ListinoJoin & body.Replace(SettoreView, SettoreBase) & tail
        End If
        Dim where2 As String = " LEFT JOIN vsuperarticoli ON vsuperarticoli.Id = varticolibase.id " &
                               promotionFacetJoin & quantityOneFacetJoin & where2Body & " AND Nlistino=?NListino"
        Return head & Regex.Replace(where2, ownFilter, String.Empty, RegexOptions.IgnoreCase) & tail
    End Function

End Module
