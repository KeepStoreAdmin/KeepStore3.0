Imports System.Collections.Generic
Imports System.Web

' SITE-PERF-2B: pannelli del menu Catalogo del computer (vedi CatalogMegaMenuRenderer). Nessuna sessione (solo IHttpHandler),
' nessun dato della richiesta: con la versione giusta la risposta e pubblica e memorizzabile a lungo; con una versione
' diversa (pagina di prima di un ricaricamento della tassonomia) stesso contenuto ma non memorizzato.
Public NotInheritable Class CatalogMenuFragmentHandler
    Implements IHttpHandler

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return True
        End Get
    End Property

    Public Sub ProcessRequest(ByVal context As HttpContext) Implements IHttpHandler.ProcessRequest
        Dim response As HttpResponse = context.Response
        response.ContentType = "text/html"
        response.Charset = "utf-8"
        response.AppendHeader("X-Robots-Tag", "noindex, nofollow")
        response.AppendHeader("X-Content-Type-Options", "nosniff")

        Dim method As String = context.Request.HttpMethod
        If Not String.Equals(method, "GET", StringComparison.OrdinalIgnoreCase) AndAlso
           Not String.Equals(method, "HEAD", StringComparison.OrdinalIgnoreCase) Then
            SetNoStore(response)
            response.AppendHeader("Allow", "GET, HEAD")
            response.StatusCode = 405
            Return
        End If

        ' SITE-PERF-2B3: m=1 = albero del menu del telefono (versione propria); ogni altro valore di m e rifiutato.
        Dim modes As String() = context.Request.QueryString.GetValues("m")
        Dim mobile As Boolean = False
        If modes IsNot Nothing Then
            If modes.Length <> 1 OrElse Not String.Equals(modes(0), "1", StringComparison.Ordinal) Then
                SetNoStore(response)
                response.StatusCode = 404
                Return
            End If
            mobile = True
        End If

        Dim panels As CatalogMegaMenuRenderer.RenderedPanels
        Try
            Dim sectors As List(Of CatalogMenuSector) = CatalogMenuProvider.LoadCatalogMenuCached()
            panels = If(mobile, CatalogMegaMenuRenderer.GetMobileTree(sectors), CatalogMegaMenuRenderer.GetPanels(sectors))
        Catch
            SetNoStore(response)
            response.StatusCode = 500
            Return
        End Try

        If String.Equals(context.Request.QueryString("v"), panels.Version, StringComparison.Ordinal) Then
            response.Cache.SetCacheability(HttpCacheability.Public)
            response.Cache.SetMaxAge(TimeSpan.FromDays(365))
            response.Cache.AppendCacheExtension("immutable")
        Else
            SetNoStore(response)
        End If
        response.Write(panels.Html)
    End Sub

    Private Shared Sub SetNoStore(ByVal response As HttpResponse)
        response.Cache.SetCacheability(HttpCacheability.NoCache)
        response.Cache.SetNoStore()
    End Sub
End Class
