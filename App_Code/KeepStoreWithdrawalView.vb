Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-LOOK-1D. Quello che si VEDE del recesso: icona, foto e righe della ricevuta. Solo letture, fuori da ogni transazione.
' Qui nessun errore esce mai: senza foto o senza righe il recesso, la ricevuta e l'e-mail funzionano lo stesso.
Public NotInheritable Class KeepStoreWithdrawalView
    ' misure nel tag: le pagine degli ordini non caricano il foglio di stile del recesso
    Public Const Icon As String = "<svg width=""20"" height=""20"" viewBox=""0 0 24 24"" fill=""none"" stroke=""currentColor"" stroke-width=""2"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true"" focusable=""false"" style=""flex:none""><path d=""M9 14 4 9l5-5""/><path d=""M4 9h10.5a5.5 5.5 0 0 1 0 11H11""/></svg>"

    Private Sub New()
    End Sub

    ' Foto della variante esatta e, se manca, dell'articolo.
    Public Shared Sub FillPhotos(ByVal connection As MySqlConnection, ByVal lines As List(Of WithdrawalLine))
        If lines Is Nothing OrElse lines.Count = 0 Then Return
        Try
            Dim articles As New List(Of String)()
            Dim variants As New List(Of String)()
            For Each line As WithdrawalLine In lines
                If line.ArticleId > 0 Then articles.Add(line.ArticleId.ToString(CultureInfo.InvariantCulture))
                If line.VariantId > 0 Then variants.Add(line.VariantId.ToString(CultureInfo.InvariantCulture))
            Next
            Dim photos As New Dictionary(Of String, List(Of String))(StringComparer.Ordinal)
            If variants.Count > 0 Then
                ReadPhotos(connection, "SELECT atc.ArticoliId, atc.id AS VarianteId, i.Immagine1, i.Immagine2, i.Immagine3, i.Immagine4, i.Immagine5, i.Immagine6 FROM articoli_tagliecolori atc " &
                                       "JOIN immagini i ON i.id = atc.immaginiId WHERE atc.id IN (" & String.Join(",", variants.ToArray()) & ")", photos)
            End If
            If articles.Count > 0 Then
                ReadPhotos(connection, "SELECT a.id, 0 AS VarianteId, a.Img1, a.Img2, a.Img3, a.Img4, a.Img5, a.Img6 FROM articoli a WHERE a.id IN (" & String.Join(",", articles.ToArray()) & ")", photos)
            End If
            For Each line As WithdrawalLine In lines
                line.PhotoNames.Clear()
                Dim found As List(Of String) = Nothing
                If line.VariantId > 0 AndAlso photos.TryGetValue(PhotoKey(line.ArticleId, line.VariantId), found) Then line.PhotoNames.AddRange(found)
                If photos.TryGetValue(PhotoKey(line.ArticleId, 0), found) Then line.PhotoNames.AddRange(found)
            Next
        Catch ex As Exception
            KeepStoreLog.Error("recesso", "result=failed code=WITHDRAWAL_PHOTOS type=" & ex.GetType().Name, Nothing, HttpContext.Current)
        End Try
    End Sub

    Private Shared Function PhotoKey(ByVal articleId As Integer, ByVal variantId As Integer) As String
        Return articleId.ToString(CultureInfo.InvariantCulture) & "|" & variantId.ToString(CultureInfo.InvariantCulture)
    End Function

    Private Shared Sub ReadPhotos(ByVal connection As MySqlConnection, ByVal sql As String, ByVal photos As Dictionary(Of String, List(Of String)))
        Using command As New MySqlCommand(sql, connection)
            Using reader As MySqlDataReader = command.ExecuteReader()
                While reader.Read()
                    Dim names As New List(Of String)()
                    For i As Integer = 2 To reader.FieldCount - 1
                        Dim name As String = If(reader.IsDBNull(i), String.Empty, Convert.ToString(reader.GetValue(i), CultureInfo.InvariantCulture).Trim())
                        If name.Length > 0 Then names.Add(name)
                    Next
                    photos(PhotoKey(Convert.ToInt32(reader.GetValue(0), CultureInfo.InvariantCulture), Convert.ToInt32(reader.GetValue(1), CultureInfo.InvariantCulture))) = names
                End While
            End Using
        End Using
    End Sub

    ' Righe di una ricevuta GIA autorizzata da chi chiama (sessione o proprietario). Vuote per il modulo senza accesso, che ha solo testo.
    Public Shared Function LoadReceiptLines(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt) As List(Of WithdrawalLine)
        Dim lines As New List(Of WithdrawalLine)()
        If receipt Is Nothing OrElse receipt.Origin <> KeepStoreWithdrawal.OriginAccount Then Return lines
        Try
            Using command As New MySqlCommand("SELECT g.ArticoliId, g.TCId, g.Codice, g.Descrizione, g.Quantita FROM recessi_righe g JOIN recessi r ON r.id = g.RecessiId " &
                                              "WHERE r.id = @id AND r.AziendeId = @companyId AND r.Origine = 1 ORDER BY g.id", connection)
                command.Parameters.Add("@id", MySqlDbType.Int32).Value = receipt.Id
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = receipt.CompanyId
                Using reader As MySqlDataReader = command.ExecuteReader()
                    While reader.Read()
                        lines.Add(New WithdrawalLine() With {
                            .ArticleId = ToInt(reader("ArticoliId")), .VariantId = ToInt(reader("TCId")),
                            .Code = KeepStoreWithdrawal.Clean(reader("Codice"), 100, False), .Description = KeepStoreWithdrawal.Clean(reader("Descrizione"), 255, False),
                            .Quantity = Convert.ToDecimal(reader("Quantita"), CultureInfo.InvariantCulture)
                        })
                    End While
                End Using
            End Using
        Catch ex As Exception
            KeepStoreLog.Error("recesso", "result=failed code=WITHDRAWAL_LINES type=" & ex.GetType().Name, Nothing, HttpContext.Current)
            Return New List(Of WithdrawalLine)()
        End Try
        FillPhotos(connection, lines)
        Return lines
    End Function

    Private Shared Function ToInt(ByVal value As Object) As Integer
        If value Is Nothing OrElse value Is DBNull.Value Then Return 0
        Return Convert.ToInt32(value, CultureInfo.InvariantCulture)
    End Function

    ' Miniatura per la pagina: la prima foto che esiste, altrimenti il segnaposto del sito.
    Public Shared Function PhotoUrl(ByVal item As Object) As String
        Dim line As WithdrawalLine = TryCast(item, WithdrawalLine)
        Try
            If line IsNot Nothing Then
                For Each name As String In line.PhotoNames
                    Dim url As String = ThemeManager.ProductThumbnailImageUrl(name)
                    If Not String.Equals(url, ThemeManager.PlaceholderProductImageUrl(), StringComparison.OrdinalIgnoreCase) AndAlso Not url.StartsWith("http://", StringComparison.OrdinalIgnoreCase) Then Return url
                Next
            End If
            Return ThemeManager.PlaceholderProductImageUrl()
        Catch
            Return String.Empty
        End Try
    End Function

    ' Prodotti dell'e-mail, con indirizzi completi. Usata da KeepStoreWithdrawalEmail per ogni singola ricevuta.
    Public Shared Function MailLines(ByVal connection As MySqlConnection, ByVal receipt As WithdrawalReceipt, ByVal siteUrl As String) As List(Of KeepStoreEmailProductLine)
        Dim result As New List(Of KeepStoreEmailProductLine)()
        For Each line As WithdrawalLine In LoadReceiptLines(connection, receipt)
            Dim photo As String = String.Empty
            Try
                photo = OrderConfirmationEmail.ResolveOrderProductImageUrl(siteUrl, line.PhotoNames.ToArray())
            Catch
                photo = String.Empty
            End Try
            result.Add(New KeepStoreEmailProductLine() With {
                .ImageUrl = photo, .ImageAlt = "", .Code = line.Code, .Description = line.Description, .Quantity = KeepStoreWithdrawal.FormatQuantity(line.Quantity), .HideDescriptionRow = True
            })
        Next
        Return result
    End Function
End Class
