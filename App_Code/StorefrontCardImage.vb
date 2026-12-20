Imports System
Imports System.Collections.Concurrent
Imports System.IO
Imports System.Web.Hosting

''' <summary>
''' SITE-CARDS-THUMB-1A. Foto delle schede prodotto (catalogo, HOME, elenchi della scheda prodotto): la miniatura "_nome"
''' del gestionale, se e larga almeno MinCardWidth e non e piu vecchia dell'originale; altrimenti l'URL ricevuto (l'originale).
''' La larghezza si legge dall'intestazione JPEG/PNG senza decodificare e senza bloccare il file (il gestionale la riscrive
''' via FTP), con una voce di cache per file che si rinnova quando cambiano data o lunghezza.
''' Galleria, zoom, anteprima rapida (data-ks-img), JSON-LD, feed ed e-mail non la usano.
''' </summary>
Public NotInheritable Class StorefrontCardImage
    Private Const ProductImageBaseUrl As String = "/Public/assets/images/articoli/"
    Private Const MinCardWidth As Integer = 400
    Private Const HeaderBytes As Integer = 65536
    Private Const MaxCacheEntries As Integer = 200000

    Private NotInheritable Class ThumbInfo
        Public Ticks As Long
        Public Length As Long
        Public Width As Integer
    End Class

    Private Shared ReadOnly Cache As New ConcurrentDictionary(Of String, ThumbInfo)(StringComparer.OrdinalIgnoreCase)

    Private Sub New()
    End Sub

    Public Shared Function CardUrl(ByVal url As String) As String
        Dim physicalDir As String = Nothing
        Try
            physicalDir = HostingEnvironment.MapPath("~" & ProductImageBaseUrl)
        Catch
            physicalDir = Nothing
        End Try
        Return CardUrl(url, physicalDir)
    End Function

    Public Shared Function CardUrl(ByVal url As String, ByVal physicalDir As String) As String
        Try
            If String.IsNullOrWhiteSpace(url) OrElse String.IsNullOrWhiteSpace(physicalDir) Then Return url
            Dim at As Integer = url.IndexOf(ProductImageBaseUrl, StringComparison.OrdinalIgnoreCase)
            If at < 0 OrElse url.StartsWith("data:", StringComparison.OrdinalIgnoreCase) OrElse url.IndexOf("://", StringComparison.Ordinal) >= 0 Then Return url
            Dim prefix As String = url.Substring(0, at + ProductImageBaseUrl.Length)
            Dim segment As String = url.Substring(prefix.Length)
            If segment.Length = 0 OrElse segment.IndexOfAny(New Char() {"/"c, "\"c, "?"c, "#"c}) >= 0 OrElse segment.StartsWith("_", StringComparison.Ordinal) Then Return url
            Dim name As String = Uri.UnescapeDataString(segment)
            If name.Length = 0 OrElse name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 OrElse name.Contains("..") Then Return url

            Dim baseDir As String = Path.GetFullPath(physicalDir)
            If Not baseDir.EndsWith(Path.DirectorySeparatorChar.ToString(), StringComparison.Ordinal) Then baseDir &= Path.DirectorySeparatorChar
            Dim thumbPath As String = Path.GetFullPath(Path.Combine(baseDir, "_" & name))
            If Not thumbPath.StartsWith(baseDir, StringComparison.OrdinalIgnoreCase) Then Return url

            Dim thumb As New FileInfo(thumbPath)
            If Not thumb.Exists OrElse thumb.Length <= 0 Then Return url
            Dim original As New FileInfo(Path.Combine(baseDir, name))
            ' Una "_" piu vecchia dell'originale e di una foto precedente (invio FTP fallito): si mostra l'originale.
            If original.Exists AndAlso thumb.LastWriteTimeUtc < original.LastWriteTimeUtc Then Return url

            Dim width As Integer
            Dim cached As ThumbInfo = Nothing
            If Cache.TryGetValue(thumbPath, cached) AndAlso cached.Ticks = thumb.LastWriteTimeUtc.Ticks AndAlso cached.Length = thumb.Length Then
                width = cached.Width
            Else
                width = ReadWidth(thumbPath)
                If Cache.Count >= MaxCacheEntries Then Cache.Clear()
                Cache(thumbPath) = New ThumbInfo With {.Ticks = thumb.LastWriteTimeUtc.Ticks, .Length = thumb.Length, .Width = width}
            End If
            If width < MinCardWidth Then Return url
            Return prefix & "_" & segment
        Catch
            Return url
        End Try
    End Function

    Private Shared Function ReadWidth(ByVal filePath As String) As Integer
        Dim head(HeaderBytes - 1) As Byte
        Dim read As Integer = 0
        Using fs As New FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite Or FileShare.Delete)
            Dim n As Integer
            Do
                n = fs.Read(head, read, head.Length - read)
                read += n
            Loop While n > 0 AndAlso read < head.Length
        End Using
        If IsPng(head, read) Then Return ReadBigEndian(head, 16, 4)
        If read < 4 OrElse head(0) <> &HFF OrElse head(1) <> &HD8 Then Return 0
        Dim i As Integer = 2
        While i + 9 < read
            If head(i) <> &HFF Then Return 0
            Dim marker As Integer = head(i + 1)
            If marker = &HFF Then
                i += 1
                Continue While
            End If
            If marker = &HD8 OrElse (marker >= &HD0 AndAlso marker <= &HD7) OrElse marker = &H1 Then
                i += 2
                Continue While
            End If
            Dim segLen As Integer = ReadBigEndian(head, i + 2, 2)
            If segLen < 2 Then Return 0
            If marker >= &HC0 AndAlso marker <= &HCF AndAlso marker <> &HC4 AndAlso marker <> &HC8 AndAlso marker <> &HCC Then
                Return ReadBigEndian(head, i + 7, 2)
            End If
            i += 2 + segLen
        End While
        Return 0
    End Function

    Private Shared Function IsPng(ByVal head As Byte(), ByVal read As Integer) As Boolean
        Return read >= 24 AndAlso head(0) = &H89 AndAlso head(1) = &H50 AndAlso head(2) = &H4E AndAlso head(3) = &H47 AndAlso
               head(12) = &H49 AndAlso head(13) = &H48 AndAlso head(14) = &H44 AndAlso head(15) = &H52
    End Function

    Private Shared Function ReadBigEndian(ByVal data As Byte(), ByVal offset As Integer, ByVal count As Integer) As Integer
        Dim value As Integer = 0
        For k As Integer = 0 To count - 1
            value = (value << 8) Or data(offset + k)
        Next
        Return value
    End Function
End Class
