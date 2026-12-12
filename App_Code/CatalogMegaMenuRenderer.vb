Imports System.Collections.Generic
Imports System.Runtime.CompilerServices
Imports System.Security.Cryptography
Imports System.Text
Imports System.Web

' SITE-PERF-2B: menu Catalogo del computer in due parti. La pagina scrive soltanto le voci dei settori (link veri, settore
' corrente e attributi di percorso calcolati dal server); i pannelli con categorie e tipologie (circa il 90% dei byte)
' arrivano una volta da catalog-menu.ashx e il browser li conserva per tutte le pagine. I pannelli sono neutri (nessun dato
' della richiesta, della sessione o dell'azienda: la tassonomia dipende solo dal database) e portano gli id che servono allo
' script per segnare il percorso corrente. La versione e l'impronta del contenuto stampato, legata all'istanza della lista
' memorizzata dal provider: una lista nuova produce pannelli e versione nuovi.
Public NotInheritable Class CatalogMegaMenuRenderer
    Public Const RendererVersion As String = "ks-megamenu-panels-1"

    Public NotInheritable Class RenderedPanels
        Private ReadOnly _html As String
        Private ReadOnly _version As String

        Public Sub New(ByVal html As String, ByVal version As String)
            _html = html
            _version = version
        End Sub

        Public ReadOnly Property Html As String
            Get
                Return _html
            End Get
        End Property

        Public ReadOnly Property Version As String
            Get
                Return _version
            End Get
        End Property
    End Class

    Private Shared ReadOnly PanelCache As New ConditionalWeakTable(Of List(Of CatalogMenuSector), RenderedPanels)()
    Private Shared ReadOnly MobileTreeCache As New ConditionalWeakTable(Of List(Of CatalogMenuSector), RenderedPanels)()

    ' SITE-PERF-2B3: phone menu. The page carries only the sectors as links (also without JavaScript); the whole tree
    ' (same markup as the former Repeaters of SiteHeader.ascx) comes from catalog-menu.ashx?m=1 with its own version.
    Public Const MobileRendererVersion As String = "ks-mobile-menu-tree-1"

    Private Sub New()
    End Sub

    Public Shared Function GetPanels(ByVal sectors As List(Of CatalogMenuSector)) As RenderedPanels
        If sectors Is Nothing Then Return CreatePanels(Nothing)
        Return PanelCache.GetValue(sectors, AddressOf CreatePanels)
    End Function

    Private Shared Function CreatePanels(ByVal sectors As List(Of CatalogMenuSector)) As RenderedPanels
        Dim html As String = RenderPanels(sectors)
        Return New RenderedPanels(html, ComputeVersion(html))
    End Function

    Public Shared Function GetMobileTree(ByVal sectors As List(Of CatalogMenuSector)) As RenderedPanels
        If sectors Is Nothing Then Return CreateMobileTree(Nothing)
        Return MobileTreeCache.GetValue(sectors, AddressOf CreateMobileTree)
    End Function

    Private Shared Function CreateMobileTree(ByVal sectors As List(Of CatalogMenuSector)) As RenderedPanels
        Dim html As String = RenderMobileTree(sectors)
        Return New RenderedPanels(html, ComputeVersion(MobileRendererVersion & "|" & html))
    End Function

    ' Same rule as before (SiteHeader.ResolveMobilePathState). Roles: "branch" = button that opens the level (only "ancestor");
    ' "all" = "Tutto in <name>"; "leaf" = direct link or tipology. Returns "", "ancestor" or "current" (at most one current per menu).
    Public Shared Function MobilePathState(ByVal scope As CatalogTaxonomyContext, ByVal item As Object, ByVal role As String) As String
        If scope Is Nothing OrElse Not scope.HasSector OrElse item Is Nothing Then Return String.Empty
        Dim onPath As Boolean = False
        Dim atEnd As Boolean = False
        Dim sector As CatalogMenuSector = TryCast(item, CatalogMenuSector)
        Dim category As CatalogMenuCategory = TryCast(item, CatalogMenuCategory)
        Dim node As CatalogMenuNode = TryCast(item, CatalogMenuNode)
        If sector IsNot Nothing Then
            onPath = sector.Id = scope.SectorId
            atEnd = Not scope.HasCategory
        ElseIf category IsNot Nothing Then
            onPath = scope.HasCategory AndAlso category.Id = scope.CategoryId AndAlso category.SettoriId = scope.SectorId
            atEnd = Not scope.HasTipology
        ElseIf node IsNot Nothing Then
            onPath = scope.HasCategory AndAlso scope.HasTipology AndAlso node.Id = scope.TipologyId AndAlso node.ParentId = scope.CategoryId
            atEnd = True
        End If
        If Not onPath Then Return String.Empty
        If String.Equals(role, "branch", StringComparison.Ordinal) Then Return "ancestor"
        Return If(atEnd, "current", String.Empty)
    End Function

    ' Attributes of the phone list in the page: address of the tree and the resolved path (also with the sector alone).
    Public Shared Function MobileListAttributes(ByVal src As String, ByVal scope As CatalogTaxonomyContext) As String
        Dim sb As New StringBuilder()
        If Not String.IsNullOrEmpty(src) Then
            sb.Append(" data-ks-menu-src='").Append(HttpUtility.HtmlAttributeEncode(src)).Append("'")
        End If
        If scope IsNot Nothing AndAlso scope.HasSector Then
            sb.Append(" data-ks-scope-sector='").Append(scope.SectorId.ToString()).Append("'")
            If scope.HasCategory Then
                sb.Append(" data-ks-scope-category='").Append(scope.CategoryId.ToString()).Append("'")
                If scope.HasTipology Then sb.Append(" data-ks-scope-tipology='").Append(scope.TipologyId.ToString()).Append("'")
            End If
        End If
        Return sb.ToString()
    End Function

    ' List in the page: one link per sector, path computed by the server. Works without JavaScript.
    Public Shared Function RenderMobileSectorLinks(ByVal sectors As List(Of CatalogMenuSector), ByVal scope As CatalogTaxonomyContext, ByVal src As String) As String
        Dim sb As New StringBuilder()
        sb.Append("<ul class=""sub-nav-menu ks-mobile-catalog-list""")
        sb.Append(MobileListAttributes(src, scope))
        sb.Append(">")
        If sectors IsNot Nothing Then
            For Each sector As CatalogMenuSector In sectors
                If sector Is Nothing Then Continue For
                sb.Append("<li class=""nav-mb-item ks-mobile-sector-item"">")
                AppendMobileSectorDirectLink(sb, sector, MobilePathState(scope, sector, "leaf"), Nothing)
                sb.Append("</li>")
            Next
        End If
        sb.Append("</ul>")
        Return sb.ToString()
    End Function

    ' Whole tree (fragment): same markup as the former Repeaters of SiteHeader.ascx, without path state; data-ks-path for the script.
    Public Shared Function RenderMobileTree(ByVal sectors As List(Of CatalogMenuSector)) As String
        Dim sb As New StringBuilder()
        sb.Append("<ul class=""sub-nav-menu ks-mobile-catalog-list"" data-ks-mobile-tree=""1"">")
        If sectors IsNot Nothing Then
            For Each sector As CatalogMenuSector In sectors
                If sector Is Nothing Then Continue For
                Dim sid As String = sector.Id.ToString()
                sb.Append("<li class=""nav-mb-item ks-mobile-sector-item"">")
                If sector.Categories IsNot Nothing AndAlso sector.Categories.Count > 0 Then
                    sb.Append("<button type=""button""").Append(PathKey("s", sector.Id, 0, "branch"))
                    sb.Append(" class=""sub-nav-link collapsed"" data-bs-toggle=""collapse"" data-bs-target='#ks-mobile-sector-").Append(sid)
                    sb.Append("' aria-expanded=""false"" aria-controls='ks-mobile-sector-").Append(sid).Append("'>")
                    AppendMobileSectorEntry(sb, sector)
                    sb.Append("<span class=""btn-open-sub"" aria-hidden=""true""></span></button>")
                    sb.Append("<div id='ks-mobile-sector-").Append(sid).Append("' class=""collapse""><ul class=""sub-nav-menu"">")
                    sb.Append("<li><a class=""sub-nav-link""").Append(PathKey("s", sector.Id, 0, "all"))
                    sb.Append(" href='").Append(Attr(sector.DefaultUrl)).Append("'>Tutto in ").Append(Html(sector.Descrizione)).Append("</a></li>")
                    For Each category As CatalogMenuCategory In sector.Categories
                        If category Is Nothing Then Continue For
                        AppendMobileCategory(sb, category)
                    Next
                    sb.Append("</ul></div>")
                Else
                    AppendMobileSectorDirectLink(sb, sector, String.Empty, PathKey("s", sector.Id, 0, "leaf"))
                End If
                sb.Append("</li>")
            Next
        End If
        sb.Append("</ul>")
        Return sb.ToString()
    End Function

    Private Shared Sub AppendMobileCategory(ByVal sb As StringBuilder, ByVal category As CatalogMenuCategory)
        Dim cid As String = category.Id.ToString()
        sb.Append("<li class=""nav-mb-item ks-mobile-category-item"">")
        If category.Children IsNot Nothing AndAlso category.Children.Count > 0 Then
            sb.Append("<button type=""button""").Append(PathKey("c", category.Id, category.SettoriId, "branch"))
            sb.Append(" class=""sub-nav-link collapsed"" data-bs-toggle=""collapse"" data-bs-target='#ks-mobile-category-").Append(cid)
            sb.Append("' aria-expanded=""false"" aria-controls='ks-mobile-category-").Append(cid).Append("'>")
            sb.Append("<span>").Append(Html(category.Descrizione)).Append("</span><span class=""btn-open-sub"" aria-hidden=""true""></span></button>")
            sb.Append("<div id='ks-mobile-category-").Append(cid).Append("' class=""collapse""><ul class=""sub-nav-menu sub-menu-level-2"">")
            sb.Append("<li><a class=""sub-nav-link body-md-2""").Append(PathKey("c", category.Id, category.SettoriId, "all"))
            sb.Append(" href='").Append(Attr(category.DefaultUrl)).Append("'>Tutto in ").Append(Html(category.Descrizione)).Append("</a></li>")
            For Each node As CatalogMenuNode In category.Children
                If node Is Nothing Then Continue For
                sb.Append("<li class=""nav-mb-item ks-mobile-tipology-item""><a class=""sub-nav-link body-md-2""").Append(PathKey("t", node.Id, node.ParentId, "leaf"))
                sb.Append(" href='").Append(Attr(node.DefaultUrl)).Append("'>").Append(Html(node.Descrizione)).Append("</a></li>")
            Next
            sb.Append("</ul></div>")
        Else
            sb.Append("<a class=""sub-nav-link ks-mobile-direct-link""").Append(PathKey("c", category.Id, category.SettoriId, "leaf"))
            sb.Append(" href='").Append(Attr(category.DefaultUrl)).Append("'><span>").Append(Html(category.Descrizione)).Append("</span></a>")
        End If
        sb.Append("</li>")
    End Sub

    Private Shared Sub AppendMobileSectorDirectLink(ByVal sb As StringBuilder, ByVal sector As CatalogMenuSector, ByVal pathState As String, ByVal pathKey As String)
        sb.Append("<a class=""sub-nav-link ks-mobile-direct-link""")
        If pathKey IsNot Nothing Then sb.Append(pathKey)
        If Not String.IsNullOrEmpty(pathState) Then AppendPathAttributes(sb, True, String.Equals(pathState, "current", StringComparison.Ordinal))
        sb.Append(" href='").Append(Attr(sector.DefaultUrl)).Append("'>")
        AppendMobileSectorEntry(sb, sector)
        sb.Append("</a>")
    End Sub

    Private Shared Sub AppendMobileSectorEntry(ByVal sb As StringBuilder, ByVal sector As CatalogMenuSector)
        Dim src As String = If(sector.ImgUrl, String.Empty).Trim()
        sb.Append("<span class=""ks-mobile-nav-entry""><span class='")
        sb.Append(If(src.Length = 0, "ks-mobile-nav-media is-empty", "ks-mobile-nav-media")).Append("'>")
        If src.Length > 0 Then
            sb.Append("<img src='").Append(Attr(src)).Append("' alt='").Append(Attr(sector.Descrizione))
            sb.Append("' onerror=""this.style.display='none';this.parentNode.classList.add('is-empty');"" />")
        End If
        sb.Append("</span><span class=""ks-mobile-nav-label"">").Append(Html(sector.Descrizione)).Append("</span></span>")
    End Sub

    Private Shared Function PathKey(ByVal kind As String, ByVal id As Integer, ByVal parentId As Integer, ByVal role As String) As String
        Return " data-ks-path='" & kind & ":" & id.ToString() & ":" & parentId.ToString() & ":" & role & "'"
    End Function

    Private Shared Function Attr(ByVal value As String) As String
        Return HttpUtility.HtmlAttributeEncode(If(value, String.Empty))
    End Function

    Private Shared Function Html(ByVal value As String) As String
        Return HttpUtility.HtmlEncode(If(value, String.Empty))
    End Function

    Public Shared Function ComputeVersion(ByVal html As String) As String
        Using sha As SHA256 = SHA256.Create()
            Dim hash As Byte() = sha.ComputeHash(Encoding.UTF8.GetBytes(RendererVersion & "|" & If(html, String.Empty)))
            Dim sb As New StringBuilder(16)
            For i As Integer = 0 To 7
                sb.Append(hash(i).ToString("x2"))
            Next
            Return sb.ToString()
        End Using
    End Function

    ' Voci dei settori (prima parte del menu, nella pagina): stesso markup di prima senza il pannello.
    Public Shared Function RenderSectorItems(ByVal sectors As List(Of CatalogMenuSector), ByVal scope As CatalogTaxonomyContext) As String
        If sectors Is Nothing OrElse sectors.Count = 0 Then
            Return "<li class='menu-item ks-header-catalog-empty'>Nessun settore disponibile.</li>"
        End If

        Dim sb As New StringBuilder()
        If scope Is Nothing Then scope = New CatalogTaxonomyContext()

        For Each sector As CatalogMenuSector In sectors
            If sector Is Nothing Then
                Continue For
            End If

            Dim sectorOnPath As Boolean = scope.HasSector AndAlso sector.Id = scope.SectorId
            sb.Append("<li class='menu-item ks-header-catalog-sector")
            If sectorOnPath Then sb.Append(" ks-header-catalog-current-sector")
            sb.Append("' data-sector-id='")
            sb.Append(sector.Id.ToString())
            sb.Append("'>")
            sb.Append("<a href='")
            sb.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
            sb.Append("' class='item-link body-text-3 ks-header-catalog-sector-link'")
            AppendPathAttributes(sb, sectorOnPath, sectorOnPath AndAlso Not scope.HasCategory)
            sb.Append(">")
            sb.Append("<span class='ks-header-catalog-media")
            If String.IsNullOrWhiteSpace(sector.ImgUrl) Then
                sb.Append(" is-empty")
            End If
            sb.Append("'>")
            If Not String.IsNullOrWhiteSpace(sector.ImgUrl) Then
                sb.Append("<img src='")
                sb.Append(HttpUtility.HtmlAttributeEncode(sector.ImgUrl))
                sb.Append("' alt='")
                sb.Append(HttpUtility.HtmlAttributeEncode(If(sector.Descrizione, String.Empty)))
                sb.Append("' onerror=""this.style.display='none';this.parentNode.classList.add('is-empty');"" />")
            Else
                sb.Append("<span class='ks-header-catalog-fallback'>")
                sb.Append(HttpUtility.HtmlEncode(SectorFallbackText(sector.Descrizione)))
                sb.Append("</span>")
            End If
            sb.Append("</span>")
            sb.Append("<span class='ks-header-catalog-sector-title'>")
            sb.Append(HttpUtility.HtmlEncode(If(sector.Descrizione, String.Empty)))
            sb.Append("</span>")
            sb.Append("<i class='icon icon-arrow-right'></i>")
            sb.Append("</a>")
            sb.Append("</li>")
        Next

        Return sb.ToString()
    End Function

    ' Pannelli dei settori (seconda parte, dal frammento): uguali a prima, senza attributi di percorso, con gli id.
    ' Una categoria porta il proprio id solo se appartiene al settore del pannello (la stessa condizione del percorso).
    Public Shared Function RenderPanels(ByVal sectors As List(Of CatalogMenuSector)) As String
        If sectors Is Nothing OrElse sectors.Count = 0 Then Return String.Empty

        Dim sb As New StringBuilder()
        For Each sector As CatalogMenuSector In sectors
            If sector Is Nothing Then
                Continue For
            End If

            sb.Append("<div class='ks-header-sector-panel' data-sector-id='")
            sb.Append(sector.Id.ToString())
            sb.Append("' aria-label='")
            sb.Append(HttpUtility.HtmlAttributeEncode(If(sector.Descrizione, String.Empty)))
            sb.Append("'>")
            sb.Append("<div class='ks-header-sector-panel-head'>")
            sb.Append("<span class='ks-header-sector-kicker'>Reparto</span>")
            sb.Append("<a href='")
            sb.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
            sb.Append("' class='ks-header-sector-title'>")
            sb.Append(HttpUtility.HtmlEncode(If(sector.Descrizione, String.Empty)))
            sb.Append("</a>")
            sb.Append("</div>")
            sb.Append("<div class='ks-header-catalog-menu-list'>")
            If sector.Categories IsNot Nothing AndAlso sector.Categories.Count > 0 Then
                For Each category As CatalogMenuCategory In sector.Categories
                    If category Is Nothing Then
                        Continue For
                    End If

                    sb.Append("<div class='ks-header-catalog-category-block'>")
                    sb.Append("<a href='")
                    sb.Append(HttpUtility.HtmlAttributeEncode(category.DefaultUrl))
                    sb.Append("' class='menu-heading body-small link ks-header-catalog-category-link'")
                    If category.SettoriId = sector.Id Then
                        sb.Append(" data-ks-category-id='")
                        sb.Append(category.Id.ToString())
                        sb.Append("'")
                    End If
                    sb.Append("><span>")
                    sb.Append(HttpUtility.HtmlEncode(If(category.Descrizione, String.Empty)))
                    sb.Append("</span></a>")

                    If category.Children IsNot Nothing AndAlso category.Children.Count > 0 Then
                        sb.Append("<ul class='ks-header-catalog-tipology-list'>")
                        For Each tipologia As CatalogMenuNode In category.Children
                            If tipologia Is Nothing Then
                                Continue For
                            End If

                            sb.Append("<li class='ks-header-catalog-tipology'>")
                            sb.Append("<a href='")
                            sb.Append(HttpUtility.HtmlAttributeEncode(tipologia.DefaultUrl))
                            sb.Append("' class='body-md-2 link ks-header-catalog-tipology-link' data-ks-tipology-id='")
                            sb.Append(tipologia.Id.ToString())
                            sb.Append("'>")
                            sb.Append(HttpUtility.HtmlEncode(If(tipologia.Descrizione, String.Empty)))
                            sb.Append("</a>")
                            sb.Append("</li>")
                        Next
                        sb.Append("</ul>")
                    Else
                        sb.Append("<a href='")
                        sb.Append(HttpUtility.HtmlAttributeEncode(category.DefaultUrl))
                        sb.Append("' class='body-md-2 link ks-header-catalog-empty-link'><span>Vedi la categoria</span></a>")
                    End If

                    sb.Append("</div>")
                Next
            Else
                sb.Append("<a href='")
                sb.Append(HttpUtility.HtmlAttributeEncode(sector.DefaultUrl))
                sb.Append("' class='body-md-2 link ks-header-catalog-empty-link'><span>Vedi il settore</span></a>")
            End If
            sb.Append("</div>")
            sb.Append("</div>")
        Next

        Return sb.ToString()
    End Function

    ' Attributi del contenitore: indirizzo dei pannelli e percorso gia risolto dal server (categoria e tipologia).
    Public Shared Function ContainerAttributes(ByVal src As String, ByVal scope As CatalogTaxonomyContext) As String
        If String.IsNullOrEmpty(src) Then Return String.Empty
        Dim sb As New StringBuilder()
        sb.Append(" data-ks-menu-src='")
        sb.Append(HttpUtility.HtmlAttributeEncode(src))
        sb.Append("'")
        If scope IsNot Nothing AndAlso scope.HasSector AndAlso scope.HasCategory Then
            sb.Append(" data-ks-scope-sector='")
            sb.Append(scope.SectorId.ToString())
            sb.Append("' data-ks-scope-category='")
            sb.Append(scope.CategoryId.ToString())
            sb.Append("'")
            If scope.HasTipology Then
                sb.Append(" data-ks-scope-tipology='")
                sb.Append(scope.TipologyId.ToString())
                sb.Append("'")
            End If
        End If
        Return sb.ToString()
    End Function

    Private Shared Sub AppendPathAttributes(ByVal sb As StringBuilder, ByVal onPath As Boolean, ByVal current As Boolean)
        If Not onPath Then Return
        sb.Append(" data-ks-current-path='")
        sb.Append(If(current, "current", "ancestor"))
        sb.Append("'")
        If current Then sb.Append(" aria-current='location'")
    End Sub

    Private Shared Function SectorFallbackText(ByVal value As String) As String
        If String.IsNullOrWhiteSpace(value) Then
            Return "KS"
        End If

        Dim parts As String() = value.Trim().Split(New Char() {" "c, "-"c, "_"c}, StringSplitOptions.RemoveEmptyEntries)
        Dim result As New StringBuilder()

        For Each part As String In parts
            If String.IsNullOrWhiteSpace(part) Then
                Continue For
            End If

            result.Append(Char.ToUpperInvariant(part.Trim()(0)))
            If result.Length >= 2 Then
                Exit For
            End If
        Next

        If result.Length = 0 Then
            Return "KS"
        End If

        Return result.ToString()
    End Function
End Class
