Option Strict On
Option Explicit On

Imports System
Imports System.Drawing
Imports System.Drawing.Drawing2D
Imports System.Drawing.Imaging
Imports System.Globalization
Imports System.IO
Imports System.Security.Cryptography
Imports System.Text
Imports System.Threading
Imports System.Web
Imports System.Web.Hosting

' SITE-CATALOG-IMAGES-LIGHT-1A: foto delle schede del catalogo in copia ridotta (lato lungo 600 px, JPEG qualita 80) invece dell'originale
' del gestionale (1000-2000 px, 250-950 KB). CardUrl trasforma solo URL di foto locali con nome semplice, esistenti e piu pesanti di 60 KB;
' in ogni altro caso restituisce l'URL ricevuto (la scheda resta come prima, mai un'immagine rotta). La versione v = lunghezza-data
' dell'originale: il gestionale sovrascrive le foto con lo stesso nome, quindi una foto cambiata ha una URL nuova.
Public NotInheritable Class ProductCardImage
    Private Sub New()
    End Sub

    Friend Const FolderVirtual As String = "~/Public/assets/images/articoli/"
    Friend Const HandlerVirtual As String = "~/product-card-image.ashx"
    Friend Const CacheVirtual As String = "~/App_Data/ProductCardImages"
    Friend Const Side As Integer = 600
    Friend Const Quality As Long = 80L
    Friend Const MinOriginalBytes As Long = 60L * 1024L
    Friend Const MaxSourceBytes As Long = 8L * 1024L * 1024L
    Friend Const MaxSidePixels As Integer = 6000
    Friend Const MaxPixels As Long = 16000000L
    Private Shared ReadOnly ReservedNames As String() = {"CON", "PRN", "AUX", "NUL",
        "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
        "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"}

    ' URL della copia per la scheda, oppure l'URL ricevuto invariato.
    Public Shared Function CardUrl(ByVal originalUrl As String) As String
        If String.IsNullOrWhiteSpace(originalUrl) Then Return originalUrl
        Try
            Dim prefix As String = VirtualPathUtility.ToAbsolute(FolderVirtual)
            If Not originalUrl.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) Then Return originalUrl
            Dim rest As String = originalUrl.Substring(prefix.Length)
            If rest.IndexOf("?"c) >= 0 OrElse rest.IndexOf("#"c) >= 0 Then Return originalUrl
            Dim name As String = SafeName(Uri.UnescapeDataString(rest))
            If name.Length = 0 Then Return originalUrl
            Dim info As FileInfo = SourceFile(name)
            If info Is Nothing OrElse Not info.Exists OrElse info.Length <= MinOriginalBytes Then Return originalUrl
            Return VirtualPathUtility.ToAbsolute(HandlerVirtual) & "?f=" & Uri.EscapeDataString(name) & "&v=" & VersionOf(info)
        Catch
            Return originalUrl
        End Try
    End Function

    ' Nome semplice gia decodificato (nessuna seconda decodifica): solo ASCII lettere, cifre, punto, trattino, trattino basso, spazio e
    ' parentesi; niente separatori, "%", ":", "..", nomi riservati di Windows, finali punto o spazio; estensione jpg, jpeg o png. "" se rifiutato.
    Friend Shared Function SafeName(ByVal raw As String) As String
        If raw Is Nothing Then Return ""
        Dim name As String = raw
        If name.Length < 5 OrElse name.Length > 150 Then Return ""
        If name.IndexOf("..", StringComparison.Ordinal) >= 0 Then Return ""
        For Each ch As Char In name
            If AscW(ch) > 126 Then Return ""
            If Not (Char.IsLetterOrDigit(ch) OrElse ch = "."c OrElse ch = "_"c OrElse ch = "-"c OrElse ch = " "c OrElse ch = "("c OrElse ch = ")"c) Then Return ""
        Next
        If name.StartsWith(" ", StringComparison.Ordinal) OrElse name.EndsWith(" ", StringComparison.Ordinal) OrElse name.EndsWith(".", StringComparison.Ordinal) Then Return ""
        Dim ext As String = Path.GetExtension(name).ToLowerInvariant()
        If ext <> ".jpg" AndAlso ext <> ".jpeg" AndAlso ext <> ".png" Then Return ""
        Dim stem As String = name.Substring(0, name.IndexOf("."c)).Trim().ToUpperInvariant()
        If stem.Length = 0 OrElse Array.IndexOf(ReservedNames, stem) >= 0 Then Return ""
        Return name
    End Function

    ' File dentro la sola cartella delle foto articolo (nessuna sottocartella), oppure Nothing.
    Friend Shared Function SourceFile(ByVal name As String) As FileInfo
        Dim physical As String = HostingEnvironment.MapPath(FolderVirtual)
        If String.IsNullOrWhiteSpace(physical) Then Return Nothing
        Dim baseDir As String = Path.GetFullPath(physical)
        If Not baseDir.EndsWith(Path.DirectorySeparatorChar.ToString(), StringComparison.Ordinal) Then baseDir &= Path.DirectorySeparatorChar
        Dim full As String = Path.GetFullPath(Path.Combine(baseDir, name))
        If Not String.Equals(Path.GetDirectoryName(full) & Path.DirectorySeparatorChar, baseDir, StringComparison.OrdinalIgnoreCase) Then Return Nothing
        Return New FileInfo(full)
    End Function

    Friend Shared Function VersionOf(ByVal info As FileInfo) As String
        Return info.Length.ToString(CultureInfo.InvariantCulture) & "-" & info.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture)
    End Function

    Friend Shared Function OriginalUrl(ByVal name As String) As String
        Return VirtualPathUtility.ToAbsolute(FolderVirtual) & Uri.EscapeDataString(name)
    End Function

    ' Copia ridotta in JPEG, oppure Nothing (formato o colori non gestiti, foto gia piccola o troppo grande): allora si usa l'originale.
    ' Si legge solo l'intestazione (validateImageData = False) e si controllano lati e pixel PRIMA di disegnare, che e il momento in cui
    ' GDI+ decodifica davvero l'immagine.
    Friend Shared Function Shrink(ByVal path As String) As Byte()
        Dim data As Byte() = File.ReadAllBytes(path)
        Using ms As New MemoryStream(data)
            Using original As Image = Image.FromStream(ms, False, False)
                Dim w As Integer = original.Width
                Dim h As Integer = original.Height
                If w <= 0 OrElse h <= 0 OrElse w > MaxSidePixels OrElse h > MaxSidePixels OrElse CLng(w) * CLng(h) > MaxPixels Then Return Nothing
                If Math.Max(w, h) <= Side Then Return Nothing
                If (original.Flags And CInt(ImageFlags.ColorSpaceCmyk)) <> 0 OrElse (original.Flags And CInt(ImageFlags.ColorSpaceYcck)) <> 0 Then Return Nothing
                Dim turn As RotateFlipType = OrientationOf(original)
                Dim scale As Double = CDbl(Side) / CDbl(Math.Max(w, h))
                Dim tw As Integer = Math.Max(1, CInt(Math.Round(w * scale)))
                Dim th As Integer = Math.Max(1, CInt(Math.Round(h * scale)))
                Using target As New Bitmap(tw, th, PixelFormat.Format24bppRgb)
                    Using g As Graphics = Graphics.FromImage(target)
                        g.Clear(Color.White)
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic
                        g.SmoothingMode = SmoothingMode.HighQuality
                        g.PixelOffsetMode = PixelOffsetMode.HighQuality
                        g.CompositingQuality = CompositingQuality.HighQuality
                        Using attributes As New ImageAttributes()
                            attributes.SetWrapMode(WrapMode.TileFlipXY)
                            g.DrawImage(original, New Rectangle(0, 0, tw, th), 0, 0, w, h, GraphicsUnit.Pixel, attributes)
                        End Using
                    End Using
                    If turn <> RotateFlipType.RotateNoneFlipNone Then target.RotateFlip(turn)
                    Dim codec As ImageCodecInfo = JpegCodec()
                    If codec Is Nothing Then Return Nothing
                    Using parameters As New EncoderParameters(1)
                        parameters.Param(0) = New EncoderParameter(System.Drawing.Imaging.Encoder.Quality, Quality)
                        Using output As New MemoryStream()
                            target.Save(output, codec, parameters)
                            Return output.ToArray()
                        End Using
                    End Using
                End Using
            End Using
        End Using
    End Function

    ' Orientamento EXIF (0x0112): il browser lo applica all'originale, GDI+ no; la copia lo applica per uscire dritta come l'originale.
    Private Shared Function OrientationOf(ByVal img As Image) As RotateFlipType
        Try
            If Array.IndexOf(img.PropertyIdList, &H112) < 0 Then Return RotateFlipType.RotateNoneFlipNone
            Dim item As PropertyItem = img.GetPropertyItem(&H112)
            If item Is Nothing OrElse item.Value Is Nothing OrElse item.Value.Length < 2 Then Return RotateFlipType.RotateNoneFlipNone
            Select Case BitConverter.ToUInt16(item.Value, 0)
                Case 2US : Return RotateFlipType.RotateNoneFlipX
                Case 3US : Return RotateFlipType.Rotate180FlipNone
                Case 4US : Return RotateFlipType.Rotate180FlipX
                Case 5US : Return RotateFlipType.Rotate90FlipX
                Case 6US : Return RotateFlipType.Rotate90FlipNone
                Case 7US : Return RotateFlipType.Rotate270FlipX
                Case 8US : Return RotateFlipType.Rotate270FlipNone
                Case Else : Return RotateFlipType.RotateNoneFlipNone
            End Select
        Catch
            Return RotateFlipType.RotateNoneFlipNone
        End Try
    End Function

    Private Shared ReadOnly JpegCodecLock As New Object()
    Private Shared _jpegCodec As ImageCodecInfo

    Private Shared Function JpegCodec() As ImageCodecInfo
        SyncLock JpegCodecLock
            If _jpegCodec Is Nothing Then
                For Each c As ImageCodecInfo In ImageCodecInfo.GetImageEncoders()
                    If c.MimeType = "image/jpeg" Then _jpegCodec = c : Exit For
                Next
            End If
            Return _jpegCodec
        End SyncLock
    End Function

    ' Copia su disco: <sha1 del nome e della misura>-<versione>.jpg in App_Data\ProductCardImages; Nothing se la cartella non e disponibile.
    Friend Shared Function CachePath(ByVal name As String, ByVal version As String, ByRef prefix As String) As String
        Try
            Dim dir As String = HostingEnvironment.MapPath(CacheVirtual)
            If String.IsNullOrWhiteSpace(dir) Then Return Nothing
            Directory.CreateDirectory(dir)
            Using sha As SHA1 = SHA1.Create()
                Dim hash As Byte() = sha.ComputeHash(Encoding.UTF8.GetBytes(name.ToLowerInvariant() & "|" & Side.ToString(CultureInfo.InvariantCulture) & "|" & Quality.ToString(CultureInfo.InvariantCulture)))
                prefix = BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant()
            End Using
            Return Path.Combine(dir, prefix & "-" & version & ".jpg")
        Catch
            Return Nothing
        End Try
    End Function
End Class

' Gestore pubblico delle copie (product-card-image.ashx?f=<nome>&v=<versione>). Nessuna sessione (le foto non aspettano la pagina).
' 200 image/jpeg: immutable per un anno se v e la versione attuale, altrimenti 5 minuti (URL vecchie in pagine o memorie del browser).
' 302 all'originale, no-store: foto non riducibile, sorgente oltre 8 MB, riduzione gia in corso nella stessa applicazione, copia non salvabile.
' 404 no-store: nome non semplice o foto assente.
Public NotInheritable Class ProductCardImageHandler
    Implements IHttpHandler

    Private Shared ReadOnly WorkLock As New Object()
    ' 1 dopo il primo errore di scrittura della copia: da li in poi l'originale (nessuna riduzione ripetuta) fino al riavvio dell'applicazione.
    Private Shared _cacheBroken As Integer

    Public ReadOnly Property IsReusable As Boolean Implements IHttpHandler.IsReusable
        Get
            Return True
        End Get
    End Property

    Public Sub ProcessRequest(ByVal context As HttpContext) Implements IHttpHandler.ProcessRequest
        Dim response As HttpResponse = context.Response
        Try
            Dim name As String = ProductCardImage.SafeName(context.Request.QueryString("f"))
            If name.Length = 0 Then NotFound(response) : Return
            Dim info As FileInfo = ProductCardImage.SourceFile(name)
            If info Is Nothing OrElse Not info.Exists Then NotFound(response) : Return
            If info.Length <= 0L OrElse info.Length > ProductCardImage.MaxSourceBytes Then ToOriginal(response, name) : Return

            Dim version As String = ProductCardImage.VersionOf(info)
            Dim requested As String = If(context.Request.QueryString("v"), "")
            Dim current As Boolean = String.Equals(requested, version, StringComparison.Ordinal)
            Dim prefix As String = ""
            Dim cachePath As String = ProductCardImage.CachePath(name, version, prefix)
            Dim bytes As Byte() = ReadCopy(cachePath)
            If bytes Is Nothing Then
                If Thread.VolatileRead(_cacheBroken) = 1 OrElse cachePath Is Nothing Then ToOriginal(response, name) : Return
                If Not Monitor.TryEnter(WorkLock, 0) Then ToOriginal(response, name) : Return
                Try
                    bytes = ReadCopy(cachePath)
                    If bytes Is Nothing Then
                        bytes = ProductCardImage.Shrink(info.FullName)
                        If bytes Is Nothing Then ToOriginal(response, name) : Return
                        StoreCopy(cachePath, prefix, bytes)
                    End If
                Finally
                    Monitor.Exit(WorkLock)
                End Try
            End If

            response.Clear()
            response.ContentType = "image/jpeg"
            response.Cache.SetCacheability(HttpCacheability.Public)
            If current Then
                response.Cache.SetMaxAge(TimeSpan.FromDays(365))
                response.Cache.AppendCacheExtension("immutable")
            Else
                response.Cache.SetMaxAge(TimeSpan.FromMinutes(5))
            End If
            response.BinaryWrite(bytes)
        Catch ex As ThreadAbortException
            Throw
        Catch
            NotFound(response)
        End Try
    End Sub

    Private Shared Function ReadCopy(ByVal cachePath As String) As Byte()
        Try
            If cachePath Is Nothing OrElse Not File.Exists(cachePath) Then Return Nothing
            Dim bytes As Byte() = File.ReadAllBytes(cachePath)
            If bytes.Length = 0 Then Return Nothing
            Return bytes
        Catch
            Return Nothing
        End Try
    End Function

    ' Scrittura con file temporaneo e spostamento; poi via le copie vecchie della stessa foto (una copia per foto). Il temporaneo non resta mai.
    Private Shared Sub StoreCopy(ByVal cachePath As String, ByVal prefix As String, ByVal bytes As Byte())
        Dim temp As String = cachePath & "." & Guid.NewGuid().ToString("N") & ".tmp"
        Try
            File.WriteAllBytes(temp, bytes)
            If Not File.Exists(cachePath) Then File.Move(temp, cachePath)
        Catch
            Interlocked.Exchange(_cacheBroken, 1)
        Finally
            Try
                If File.Exists(temp) Then File.Delete(temp)
            Catch
            End Try
        End Try
        Try
            Dim dir As String = Path.GetDirectoryName(cachePath)
            For Each old As String In Directory.GetFiles(dir, prefix & "-*.jpg")
                If Not String.Equals(old, cachePath, StringComparison.OrdinalIgnoreCase) Then
                    Try
                        File.Delete(old)
                    Catch
                    End Try
                End If
            Next
        Catch
        End Try
    End Sub

    Private Shared Sub NoStore(ByVal response As HttpResponse)
        response.Cache.SetCacheability(HttpCacheability.NoCache)
        response.Cache.SetNoStore()
    End Sub

    Private Shared Sub ToOriginal(ByVal response As HttpResponse, ByVal name As String)
        response.Clear()
        NoStore(response)
        response.StatusCode = 302
        response.RedirectLocation = ProductCardImage.OriginalUrl(name)
    End Sub

    Private Shared Sub NotFound(ByVal response As HttpResponse)
        response.Clear()
        NoStore(response)
        response.TrySkipIisCustomErrors = True
        response.StatusCode = 404
        response.ContentType = "text/plain"
        response.Write("Not found")
    End Sub
End Class
