Option Strict On
Option Explicit On

Imports System
Imports System.Data
Imports System.Globalization
Imports System.IO
Imports System.Text
Imports System.Text.RegularExpressions
Imports System.Web
Imports System.Web.Hosting
Imports MySql.Data.MySqlClient

' SITE-BANNER-CART-1A (progetto BANNER-UNICO-1A, docs/decisioni/BANNER-UNICO-1A.md): messaggio di servizio del carrello, posizione 6.
' Il primo banner visibile dell'azienda risolta, letto da vbannersito con StorefrontBannerSlots; ogni esito diverso dalle righe
' (vista assente, errore) = nessun banner. Solo testo, immagine facoltativa presa solo dalla cartella banner/ (nome semplice,
' copia leggera, misure del file, caricamento pigro), nessuna immagine predefinita. Collegamento con le regole di
' StorefrontBannerLinkPolicy; link vuoto o non sicuro = nessun collegamento e nessun pulsante (contratto, sezione 1).
' La pagina decide quando mostrarlo e quale dominio e il proprio (carrello.aspx.vb, BindCartBanner); qui nessuna sessione e nessuna scrittura.
' ResolveLink, IsPlainImageName, CleanText e Render sono pure: le prova Tools/Test-SiteBannerCart.ps1.
Public NotInheritable Class StorefrontCartBannerView
    Public BannerId As Integer
    Public Title As String = String.Empty
    Public Subtitle As String = String.Empty
    Public LinkMode As String = StorefrontBannerLinkPolicy.ModeNone
    Public LinkUrl As String = String.Empty
    Public ButtonText As String = String.Empty
    Public ImageUrl As String = String.Empty
    Public ImageWidth As Integer
    Public ImageHeight As Integer
End Class

Public NotInheritable Class StorefrontCartBanner
    Public Const BannerFolder As String = "/Public/assets/images/banner/"
    Private Shared ReadOnly DefaultButtonText As String = "Scopri di pi" & ChrW(249)
    Private Shared ReadOnly UnsafeNameChars As Char() = BuildUnsafeNameChars()

    Private Sub New()
    End Sub

    Private Shared Function BuildUnsafeNameChars() As Char()
        Dim chars As New StringBuilder("/\:?#%&" & ChrW(34) & "<>|*")
        For Each ch As Char In Path.GetInvalidFileNameChars()
            chars.Append(ch)
        Next
        Return chars.ToString().ToCharArray()
    End Function

    ' Lettura e disegno del banner per la pagina. Stringa vuota = nessun banner (anche con la vista assente). Un errore di lettura o di disegno sale alla pagina, che lo registra.
    Public Shared Function ReadHtml(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal isOwnHost As Func(Of String, Boolean)) As String
        Dim slots As StorefrontBannerSlotsResult = StorefrontBannerSlots.Read(connection, companyId, StorefrontBannerSlots.PositionCart)
        If slots.Outcome = StorefrontBannerSlotsOutcome.Failed AndAlso slots.Failure IsNot Nothing Then Throw slots.Failure
        If slots.Outcome <> StorefrontBannerSlotsOutcome.Rows Then Return String.Empty
        Dim rows As DataTable = StorefrontBannerSlots.ToBannerRows(slots.Rows, StorefrontBannerSlots.PositionCart)
        For Each row As DataRow In rows.Rows
            Dim view As StorefrontCartBannerView = BuildView(row, isOwnHost)
            Dim html As String = Render(view)
            If html.Length > 0 Then Return html
        Next
        Return String.Empty
    End Function

    Private Shared Function BuildView(ByVal row As DataRow, ByVal isOwnHost As Func(Of String, Boolean)) As StorefrontCartBannerView
        Dim view As New StorefrontCartBannerView()
        view.BannerId = If(row.IsNull("id"), 0, Convert.ToInt32(row("id"), CultureInfo.InvariantCulture))
        view.Title = CleanText(row("Caption"))
        view.Subtitle = CleanText(row("Description"))
        If String.Equals(view.Subtitle, view.Title, StringComparison.OrdinalIgnoreCase) Then view.Subtitle = String.Empty
        view.ButtonText = CleanText(row("ButtonText"))
        Dim mode As String = Nothing
        Dim href As String = Nothing
        ResolveLink(Convert.ToString(row("LinkUrl"), CultureInfo.InvariantCulture), Convert.ToString(row("Target"), CultureInfo.InvariantCulture),
                    isOwnHost, AddressOf ToAbsoluteVirtual, mode, href)
        view.LinkMode = mode
        view.LinkUrl = href
        SetImage(view, Convert.ToString(row("Image"), CultureInfo.InvariantCulture))
        Return view
    End Function

    Private Shared Function ToAbsoluteVirtual(ByVal path As String) As String
        Try
            Return VirtualPathUtility.ToAbsolute(path)
        Catch ex As HttpException
            Return String.Empty
        Catch ex As ArgumentException
            Return String.Empty
        End Try
    End Function

    ' Modo e indirizzo del collegamento. Nessun collegamento (mode none, href vuoto) quando il gestionale dice "No Link", quando il
    ' link e vuoto, quando punta a un altro dominio senza "Link Esterno" e quando non supera il controllo finale.
    Public Shared Sub ResolveLink(ByVal rawLink As String, ByVal rawTarget As String, ByVal isOwnHost As Func(Of String, Boolean),
                                  ByVal toAbsolute As Func(Of String, String), ByRef mode As String, ByRef href As String)
        mode = StorefrontBannerLinkPolicy.ModeNone
        href = String.Empty
        Dim raw As String = HttpUtility.HtmlDecode(If(rawLink, String.Empty)).Trim()
        If raw.Length = 0 Then Return
        Dim wanted As String = StorefrontBannerLinkPolicy.ResolveMode(rawTarget, raw)
        If wanted = StorefrontBannerLinkPolicy.ModeNone Then Return

        Dim absoluteLink As String = String.Empty
        Dim host As String = String.Empty
        If StorefrontBannerLinkPolicy.TryExternal(raw, absoluteLink, host) Then
            If Not isOwnHost(host) Then
                If wanted <> StorefrontBannerLinkPolicy.ModeExternal Then Return
                mode = StorefrontBannerLinkPolicy.ModeExternal
                href = absoluteLink
                Return
            End If
        End If

        Dim candidate As String = raw.Replace("\", "/")
        Dim absolute As Uri = Nothing
        If Uri.TryCreate(candidate, UriKind.Absolute, absolute) AndAlso absolute IsNot Nothing AndAlso
           (absolute.Scheme = Uri.UriSchemeHttp OrElse absolute.Scheme = Uri.UriSchemeHttps) Then
            If absolute.UserInfo.Length > 0 Then Return
            If Not isOwnHost(absolute.DnsSafeHost) Then Return
            candidate = absolute.PathAndQuery
        ElseIf candidate.StartsWith("~", StringComparison.Ordinal) Then
            candidate = toAbsolute(candidate)
        End If
        If StorefrontBannerLinkPolicy.IsSafeLink(candidate) Then
            mode = StorefrontBannerLinkPolicy.ModeInternal
            href = candidate
        End If
    End Sub

    ' Nome di file semplice della cartella banner/: niente percorsi, schemi, query, ".." ne caratteri non ammessi o spazi ai bordi.
    Public Shared Function IsPlainImageName(ByVal name As String) As Boolean
        If String.IsNullOrEmpty(name) OrElse name.Trim().Length <> name.Length OrElse name.Length > 200 Then Return False
        If name.IndexOfAny(UnsafeNameChars) >= 0 OrElse name.Contains("..") Then Return False
        If name.StartsWith("http", StringComparison.OrdinalIgnoreCase) Then Return False
        Return True
    End Function

    Private Shared Sub SetImage(ByVal view As StorefrontCartBannerView, ByVal rawName As String)
        Dim name As String = If(rawName, String.Empty).Trim()
        If Not IsPlainImageName(name) Then Return
        Dim url As String = BannerFolder & name
        Dim physical As String = HostingEnvironment.MapPath("~" & url)
        If String.IsNullOrEmpty(physical) OrElse Not File.Exists(physical) Then Return
        Dim size As Integer() = KeepStoreImageHeader.ReadSize(physical)
        If size Is Nothing OrElse size.Length < 2 OrElse size(0) <= 0 OrElse size(1) <= 0 OrElse size(0) > 20000 OrElse size(1) > 20000 Then Return
        view.ImageUrl = StorefrontBannerImage.LightUrl(url)
        view.ImageWidth = size(0)
        view.ImageHeight = size(1)
    End Sub

    ' Testo del gestionale: entita decodificate, spazi compattati; un indirizzo da solo non e un testo.
    Public Shared Function CleanText(ByVal value As Object) As String
        Dim text As String = HttpUtility.HtmlDecode(If(value Is Nothing OrElse value Is DBNull.Value, String.Empty, Convert.ToString(value, CultureInfo.InvariantCulture)))
        text = Regex.Replace(text, "\s+", " ").Trim()
        If text.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse text.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then Return String.Empty
        Return text
    End Function

    ' Disegno del banner, ogni testo e attributo codificato. Senza titolo nessun banner.
    Public Shared Function Render(ByVal view As StorefrontCartBannerView) As String
        If view Is Nothing OrElse String.IsNullOrWhiteSpace(view.Title) Then Return String.Empty
        Dim mode As String = StorefrontBannerLinkPolicy.NormalizeMode(view.LinkMode)
        Dim hasLink As Boolean = mode <> StorefrontBannerLinkPolicy.ModeNone AndAlso Not String.IsNullOrEmpty(view.LinkUrl)
        If Not hasLink Then mode = StorefrontBannerLinkPolicy.ModeNone
        Dim title As String = HttpUtility.HtmlEncode(view.Title)
        Dim html As New StringBuilder()
        ' SITE-BANNER-CLICK-1A: id del banner per il conteggio dei click (js/banner-click.js).
        html.Append("<aside class=""ks-cart-banner""")
        If view.BannerId > 0 Then html.Append(" data-ks-banner-id=""").Append(view.BannerId.ToString(CultureInfo.InvariantCulture)).Append("""")
        html.Append(" aria-label=""In evidenza"">")
        If Not String.IsNullOrEmpty(view.ImageUrl) AndAlso view.ImageWidth > 0 AndAlso view.ImageHeight > 0 Then
            html.Append(StorefrontBannerLinkPolicy.OpenTag(mode, view.LinkUrl, view.Title, "ks-cart-banner-media"))
            html.Append("<img src=""").Append(HttpUtility.HtmlAttributeEncode(view.ImageUrl)).Append("""")
            html.Append(String.Format(CultureInfo.InvariantCulture, " width=""{0}"" height=""{1}""", view.ImageWidth, view.ImageHeight))
            html.Append(" loading=""lazy"" decoding=""async"" alt=""").Append(title).Append(""" />")
            html.Append(StorefrontBannerLinkPolicy.CloseTag(mode))
        End If
        html.Append("<div class=""ks-cart-banner-body"">")
        html.Append("<p class=""ks-cart-banner-title"">").Append(title).Append("</p>")
        If Not String.IsNullOrWhiteSpace(view.Subtitle) Then html.Append("<p class=""ks-cart-banner-copy"">").Append(HttpUtility.HtmlEncode(view.Subtitle)).Append("</p>")
        If hasLink Then
            Dim buttonText As String = If(String.IsNullOrWhiteSpace(view.ButtonText), DefaultButtonText, view.ButtonText)
            html.Append("<a href=""").Append(HttpUtility.HtmlEncode(view.LinkUrl)).Append(""" class=""tf-btn btn-line ks-cart-banner-cta""")
            html.Append(StorefrontBannerLinkPolicy.TargetAttributes(mode)).Append(">")
            html.Append("<span>").Append(HttpUtility.HtmlEncode(buttonText)).Append("</span>").Append(StorefrontBannerLinkPolicy.NewTabHint(mode)).Append("</a>")
        End If
        html.Append("</div></aside>")
        Return html.ToString()
    End Function
End Class
