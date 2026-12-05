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
