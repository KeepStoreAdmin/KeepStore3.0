Imports System
Imports System.Collections.Concurrent
Imports System.IO
Imports System.Security.Cryptography
Imports System.Web.Hosting

''' <summary>
''' SITE-BANNER-LIGHT-1A. Banner della HOME (cartelle banner/ e slideshows/): copia leggera in &lt;cartella&gt;/light/&lt;impronta&gt;.jpg,
''' dove l'impronta sono i primi 16 esadecimali dello SHA-256 dei byte dell'originale (stessa regola dello script
''' Tools/Update-KeepStoreBannerImages.ps1 e della maschera banner del gestionale). La copia si usa solo se esiste e ha la misura
''' attesa: larghezza min(1200, originale) e altezza proporzionale con 1 px di tolleranza. Altrimenti l'URL ricevuto (l'originale).
''' In memoria restano solo impronta e misure, legate a data e lunghezza dei file: un banner sostituito con lo stesso nome ha
''' un'impronta nuova, e la copia del contenuto vecchio non si mostra mai. Il nome cambia col contenuto, quindi la cache del
''' browser e sempre giusta.
''' </summary>
Public NotInheritable Class StorefrontBannerImage
    Public Const LightFolder As String = "light"
    Public Const MaxLightWidth As Integer = 1200
    Private Const MaxOriginalBytes As Long = 20L * 1024L * 1024L
    Private Const MaxCacheEntries As Integer = 20000
    Private Shared ReadOnly BannerFolders As String() = {"/Public/assets/images/banner/", "/Public/assets/images/slideshows/"}

    Private NotInheritable Class FileFacts
        Public Ticks As Long
        Public Length As Long
        Public Hex As String
        Public Size As Integer()
        Public Complete As Boolean
    End Class

    Private Shared ReadOnly Cache As New ConcurrentDictionary(Of String, FileFacts)(StringComparer.OrdinalIgnoreCase)

    Private Sub New()
    End Sub

    Public Shared Function LightUrl(ByVal url As String) As String
        Return LightUrl(url, Function(virtualPath As String) HostingEnvironment.MapPath("~" & virtualPath))
    End Function

    Public Shared Function LightUrl(ByVal url As String, ByVal mapPath As Func(Of String, String)) As String
        Try
            If String.IsNullOrWhiteSpace(url) OrElse mapPath Is Nothing Then Return url
            Dim folder As String = Nothing
            For Each candidate As String In BannerFolders
                If url.StartsWith(candidate, StringComparison.OrdinalIgnoreCase) Then folder = url.Substring(0, candidate.Length)
            Next
            If folder Is Nothing Then Return url
            Dim name As String = url.Substring(folder.Length)
            If name.Length = 0 OrElse name.IndexOfAny(New Char() {"/"c, "\"c, "?"c, "#"c}) >= 0 OrElse name.Contains("..") OrElse
               name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 Then Return url

            Dim originalPath As String = mapPath(url)
            If String.IsNullOrWhiteSpace(originalPath) Then Return url
            Dim original As New FileInfo(originalPath)
            If Not original.Exists OrElse original.Length <= 0 OrElse original.Length > MaxOriginalBytes Then Return url
            Dim facts As FileFacts = Read(original, True)
            If facts Is Nothing OrElse facts.Hex Is Nothing OrElse facts.Size Is Nothing Then Return url

            Dim lightName As String = facts.Hex & ".jpg"
            Dim light As New FileInfo(Path.Combine(original.DirectoryName, LightFolder, lightName))
            If Not light.Exists OrElse light.Length <= 0 Then Return url
            Dim lightFacts As FileFacts = Read(light, False)
            ' SITE-BANNER-LIGHT-1B: una copia senza FF D9 finale (upload interrotto) non si serve mai.
            If lightFacts Is Nothing OrElse Not lightFacts.Complete Then Return url
            Dim size As Integer() = If(lightFacts Is Nothing, Nothing, lightFacts.Size)
            Dim expectedWidth As Integer = Math.Min(MaxLightWidth, facts.Size(0))
            Dim expectedHeight As Integer = CInt(Math.Round(facts.Size(1) * CDbl(expectedWidth) / facts.Size(0), MidpointRounding.AwayFromZero))
            If size Is Nothing OrElse size(0) <> expectedWidth OrElse Math.Abs(size(1) - expectedHeight) > 1 Then Return url
            Return folder & LightFolder & "/" & lightName
        Catch
            Return url
        End Try
    End Function

    ' Impronta (solo per l'originale) e misure, rilette quando cambiano data o lunghezza del file.
    Private Shared Function Read(ByVal info As FileInfo, ByVal withHash As Boolean) As FileFacts
        Dim cached As FileFacts = Nothing
        If Cache.TryGetValue(info.FullName, cached) AndAlso cached.Ticks = info.LastWriteTimeUtc.Ticks AndAlso cached.Length = info.Length AndAlso
           (cached.Hex IsNot Nothing OrElse Not withHash) Then Return cached
        Dim facts As New FileFacts With {.Ticks = info.LastWriteTimeUtc.Ticks, .Length = info.Length, .Size = KeepStoreImageHeader.ReadSize(info.FullName)}
        If withHash Then facts.Hex = Sha256Prefix(info.FullName)
        If Not withHash Then
            Try
                facts.Complete = KeepStoreImageHeader.EndsWithJpegEoi(info.FullName)
            Catch ex As IOException
                Return facts ' file occupato da chi lo scrive: si serve l'originale e non si ricorda l'esito
            End Try
        End If
        If Cache.Count >= MaxCacheEntries Then Cache.Clear()
        Cache(info.FullName) = facts
        Return facts
    End Function

    Private Shared Function Sha256Prefix(ByVal filePath As String) As String
        Using fs As New FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite Or FileShare.Delete)
            Using sha As SHA256 = SHA256.Create()
                Return BitConverter.ToString(sha.ComputeHash(fs)).Replace("-", String.Empty).Substring(0, 16).ToLowerInvariant()
            End Using
        End Using
    End Function
End Class
