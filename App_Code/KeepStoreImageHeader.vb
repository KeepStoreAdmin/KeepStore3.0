Imports System
Imports System.IO

''' <summary>
''' SITE-BANNER-LIGHT-1A. Larghezza e altezza di un JPEG o PNG lette dall'intestazione (marcatore SOFn, blocco IHDR), senza decodificare
''' l'immagine, senza System.Drawing e senza bloccare il file (il gestionale lo puo riscrivere via FTP). Nothing se illeggibile.
''' Non applica l'orientamento EXIF, come ReadLocalImageSize della HOME.
''' </summary>
Public NotInheritable Class KeepStoreImageHeader
    Private Const HeaderBytes As Integer = 65536

    Private Sub New()
    End Sub

    Public Shared Function ReadSize(ByVal filePath As String) As Integer()
        Try
            Dim head(HeaderBytes - 1) As Byte
            Dim read As Integer = 0
            Using fs As New FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite Or FileShare.Delete)
                Dim n As Integer
                Do
                    n = fs.Read(head, read, head.Length - read)
                    read += n
                Loop While n > 0 AndAlso read < head.Length
            End Using
            If read >= 24 AndAlso head(0) = &H89 AndAlso head(1) = &H50 AndAlso head(2) = &H4E AndAlso head(3) = &H47 AndAlso
               head(12) = &H49 AndAlso head(13) = &H48 AndAlso head(14) = &H44 AndAlso head(15) = &H52 Then
                Return Valid(BigEndian(head, 16, 4), BigEndian(head, 20, 4))
            End If
            If read < 4 OrElse head(0) <> &HFF OrElse head(1) <> &HD8 Then Return Nothing
            Dim i As Integer = 2
            While i + 9 < read
                If head(i) <> &HFF Then Return Nothing
                Dim marker As Integer = head(i + 1)
                If marker = &HFF Then
                    i += 1
                    Continue While
                End If
                If marker = &HD8 OrElse (marker >= &HD0 AndAlso marker <= &HD7) OrElse marker = &H1 Then
                    i += 2
                    Continue While
                End If
                Dim segLen As Integer = BigEndian(head, i + 2, 2)
                If segLen < 2 Then Return Nothing
                If marker >= &HC0 AndAlso marker <= &HCF AndAlso marker <> &HC4 AndAlso marker <> &HC8 AndAlso marker <> &HCC Then
                    Return Valid(BigEndian(head, i + 7, 2), BigEndian(head, i + 5, 2))
                End If
                i += 2 + segLen
            End While
            Return Nothing
        Catch
            Return Nothing
        End Try
    End Function

    ''' <summary>
    ''' SITE-BANNER-LIGHT-1B. True se il file termina con il marcatore di fine JPEG (FF D9), letto dalla fine del file e non dal
    ''' buffer di testa. Un caricamento FTP interrotto lascia l'intestazione intatta e la coda mancante. Lascia passare IOException
    ''' (file occupato da chi lo scrive), cosi chi chiama puo non ricordare l'esito.
    ''' </summary>
    Public Shared Function EndsWithJpegEoi(ByVal filePath As String) As Boolean
        Using fs As New FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite Or FileShare.Delete)
            If fs.Length < 4 Then Return False
            fs.Seek(-2, SeekOrigin.End)
            Dim tail(1) As Byte
            If fs.Read(tail, 0, 2) <> 2 Then Return False
            Return tail(0) = &HFF AndAlso tail(1) = &HD9
        End Using
    End Function

    Private Shared Function Valid(ByVal width As Integer, ByVal height As Integer) As Integer()
        If width <= 0 OrElse height <= 0 Then Return Nothing
        Return New Integer() {width, height}
    End Function

    Private Shared Function BigEndian(ByVal data As Byte(), ByVal offset As Integer, ByVal count As Integer) As Integer
        Dim value As Integer = 0
        For k As Integer = 0 To count - 1
            value = (value << 8) Or data(offset + k)
        Next
        Return value
    End Function
End Class
