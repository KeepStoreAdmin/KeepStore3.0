Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports System.Text
Imports System.Web
Imports Microsoft.VisualBasic
Imports MySql.Data.MySqlClient

' ORDER-WITHDRAWAL-ONLINE-1C. Testi e scelte del recesso, una sola fonte per il sito (condizioni, recesso.aspx) e per l'e-mail d'ordine.
' Nessuna dipendenza da altre classi del sito e nessuna lettura della richiesta: l'e-mail parte anche dal server.
Public NotInheritable Class WithdrawalSettings
    Public Property Active As Boolean
    Public Property CustomerPaysReturn As Boolean
    Public Property ReturnAddress As String = String.Empty
    Public Property Exclusions As String = String.Empty
End Class

' Un titolo (vuoto nella premessa) e i suoi paragrafi, in testo semplice: chi li mostra li codifica.
Public NotInheritable Class WithdrawalSection
    Public Property Title As String = String.Empty
    Public Property Paragraphs As New List(Of String)()
End Class

Public NotInheritable Class KeepStoreWithdrawalText
    ' Ordine fatto dal sito: la stessa regola per recesso.aspx, l'elenco ordini e l'e-mail. "d" = documenti.
    Friend Const WebOrderSql As String = "(d.Ordine_Web = 1 OR d.OrigineOrdine = 'WEB')"

    Private Sub New()
    End Sub

    ' Accenti scritti cosi perche il file resti in caratteri semplici, qualunque codifica usi chi lo compila.
    Friend Shared Function T(ByVal value As String) As String
        Return value.Replace("a`", ChrW(224)).Replace("e`", ChrW(232)).Replace("e'", ChrW(233)).Replace("o`", ChrW(242)).Replace("u`", ChrW(249)).Replace("i`", ChrW(236)).Replace("E`", ChrW(200))
    End Function

    ' Scelte dell'azienda. Con orderId > 0 risponde "acceso" solo se il documento e un ordine del sito di quell'azienda.
    ' Un database non allineato (tabella o colonna assente) e una funzione spenta; ogni altro errore lo decide chi chiama.
    Public Shared Function ReadSettings(ByVal connection As MySqlConnection, ByVal companyId As Integer, ByVal orderId As Integer) As WithdrawalSettings
        Dim result As New WithdrawalSettings()
        If companyId <= 0 Then Return result
        Try
            Using command As New MySqlCommand("SELECT e.RecessoAttivo, e.RecessoSpeseCliente, e.RecessoIndirizzo, e.RecessoEsclusioni FROM aziende_ecommerce e WHERE e.AziendeId = @companyId " &
                                              "AND NOT EXISTS (SELECT 1 FROM recessi r JOIN recessi_righe g ON g.RecessiId = r.id WHERE 1 = 0)" &
                                              If(orderId > 0, " AND EXISTS (SELECT 1 FROM documenti d WHERE d.id = @orderId AND d.AziendeId = e.AziendeId AND d.TipoDocumentiId = 4 AND " & WebOrderSql & ")", ""), connection)
                command.CommandTimeout = 5
                command.Parameters.Add("@companyId", MySqlDbType.Int32).Value = companyId
                If orderId > 0 Then command.Parameters.Add("@orderId", MySqlDbType.Int32).Value = orderId
                Using reader As MySqlDataReader = command.ExecuteReader(CommandBehavior.SingleRow)
                    If reader.Read() Then
                        result.Active = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture) = 1
                        result.CustomerPaysReturn = Convert.ToInt32(reader(1), CultureInfo.InvariantCulture) = 1
                        result.ReturnAddress = Plain(reader(2), 300)
                        result.Exclusions = Plain(reader(3), 4000)
                    End If
                End Using
            End Using
        Catch ex As MySqlException When ex.Number = 1054 OrElse ex.Number = 1146
            Return New WithdrawalSettings()
        End Try
        Return result
    End Function

    ' Indirizzo su due righe, uguale sul sito e nell'e-mail.
    Public Shared Function AddressLines(ByVal street As String, ByVal postalCode As String, ByVal city As String, ByVal province As String) As String
        Dim line As String = (Plain(postalCode, 20) & " " & Plain(city, 100)).Trim()
        If Plain(province, 50).Length > 0 Then line = (line & " (" & Plain(province, 50) & ")").Trim()
        Return (Plain(street, 200) & vbLf & line).Trim()
    End Function

    ' Informazioni sul recesso. Spento = elenco vuoto. pageUrl = indirizzo della funzione, serve solo fuori dal sito (e-mail).
    Public Shared Function Sections(ByVal settings As WithdrawalSettings, ByVal companyName As String, ByVal address As String, ByVal email As String, ByVal pageUrl As String) As List(Of WithdrawalSection)
        Dim list As New List(Of WithdrawalSection)()
        If settings Is Nothing OrElse Not settings.Active Then Return list
        companyName = Plain(companyName, 300)
        address = Plain(address, 500)
        email = Plain(email, 200)
        pageUrl = Plain(pageUrl, 500)
        Dim shipTo As String = If(Plain(settings.ReturnAddress, 300).Length > 0, settings.ReturnAddress, address)
        Add(list, "",
            "Se acquisti come consumatore hai diritto di recedere dal contratto entro 14 giorni, senza indicarne il motivo. Il termine scade dopo 14 giorni dal giorno in cui tu, o una persona da te indicata diversa dal corriere, ricevete i prodotti; se i prodotti dello stesso ordine arrivano separatamente, dal giorno in cui ricevete l'ultimo.")
        Add(list, "Come recedere",
            "Usa la funzione <<Reso: recedere dal contratto qui>> del nostro sito" & If(pageUrl.Length > 0, " (" & pageUrl & ")", "") & ", dal dettaglio dell'ordine o dal fondo di ogni pagina, e premi <<Conferma recesso>>: ricevi subito una conferma con contenuto, data e ora. Puoi recedere anche con una qualsiasi dichiarazione esplicita, per esempio per e-mail o per posta" &
            If(email.Length > 0, ", scrivendo a " & email, "") & ". Basta inviare la comunicazione prima che scada il termine.")
        Add(list, "Restituzione dei prodotti",
            "Rispedisci o consegna i prodotti senza ritardo e comunque entro 14 giorni dal giorno in cui ci hai comunicato il recesso" & If(shipTo.Length > 0, ", a questo indirizzo: " & OneLine(shipTo), "") & ". " &
            If(settings.CustomerPaysReturn, "Il costo diretto della restituzione e` a tuo carico.", "Il costo della restituzione e` a nostro carico."),
            "Rispondi solo della diminuzione di valore dei prodotti dovuta a un uso diverso da quello necessario per stabilirne natura, caratteristiche e funzionamento.")
        Add(list, "Rimborso",
            "Ti rimborsiamo tutti i pagamenti ricevuti, comprese le spese di consegna standard, senza ritardo e comunque entro 14 giorni dal giorno in cui siamo informati del recesso, con lo stesso mezzo di pagamento usato per l'ordine, salvo diverso accordo e senza costi per te. Non sono rimborsati i costi aggiuntivi di una consegna diversa da quella standard. Possiamo trattenere il rimborso finche' non riceviamo i prodotti o la prova che li hai rispediti, se precedente.")
        Add(list, "Quando il recesso non si applica",
            "Il recesso e` escluso nei casi previsti dall'articolo 59 del Codice del consumo, per esempio per i prodotti su misura o personalizzati, per quelli che rischiano di deteriorarsi e per i prodotti sigillati che non si prestano a essere restituiti per motivi igienici, se aperti dopo la consegna.",
            Plain(settings.Exclusions, 4000))
        Add(list, "Modulo tipo di recesso",
            "Se preferisci scriverci, puoi copiare questo testo: Destinatario: " & companyName & If(address.Length > 0, ", " & OneLine(address), "") & If(email.Length > 0, ", " & email, "") &
            ". Con la presente io notifico il recesso dal mio contratto di vendita dei seguenti prodotti: ... Ordinati il ... e ricevuti il ... Nome del consumatore: ... Indirizzo del consumatore: ... Firma (solo se il modulo e` su carta) e data: ...")
        Return list
    End Function

    Public Shared Function Html(ByVal sections As List(Of WithdrawalSection), ByVal titleClass As String) As String
        Dim sb As New StringBuilder()
        If sections Is Nothing Then Return String.Empty
        For Each section As WithdrawalSection In sections
            If section.Title.Length > 0 Then sb.Append("<h3").Append(If(String.IsNullOrEmpty(titleClass), "", " class=""" & HttpUtility.HtmlAttributeEncode(titleClass) & """")).Append(">").Append(HttpUtility.HtmlEncode(section.Title)).Append("</h3>")
            For Each paragraph As String In section.Paragraphs
                sb.Append("<p>").Append(HttpUtility.HtmlEncode(paragraph).Replace(vbLf, "<br />")).Append("</p>")
            Next
        Next
        Return sb.ToString()
    End Function

    Public Shared Function PlainText(ByVal sections As List(Of WithdrawalSection)) As String
        Dim sb As New StringBuilder()
        If sections Is Nothing Then Return String.Empty
        For Each section As WithdrawalSection In sections
            If section.Title.Length > 0 Then sb.Append(vbCrLf).Append(section.Title).Append(vbCrLf)
            For Each paragraph As String In section.Paragraphs
                sb.Append(paragraph.Replace(vbLf, vbCrLf)).Append(vbCrLf)
            Next
        Next
        Return sb.ToString()
    End Function

    Private Shared Sub Add(ByVal list As List(Of WithdrawalSection), ByVal title As String, ByVal ParamArray paragraphs As String())
        Dim section As New WithdrawalSection() With {.Title = T(title)}
        For Each paragraph As String In paragraphs
            If paragraph.Length > 0 Then section.Paragraphs.Add(T(paragraph).Replace("<<", ChrW(171)).Replace(">>", ChrW(187)))
        Next
        list.Add(section)
    End Sub

    Private Shared Function OneLine(ByVal value As String) As String
        Return value.Replace(vbCr, "").Replace(vbLf, ", ")
    End Function

    ' Mai Nothing, a capo di un solo tipo, niente caratteri di controllo.
    Private Shared Function Plain(ByVal value As Object, ByVal maxLength As Integer) As String
        If value Is Nothing OrElse value Is DBNull.Value Then Return String.Empty
        Dim sb As New StringBuilder()
        For Each c As Char In Convert.ToString(value, CultureInfo.InvariantCulture).Replace(vbCrLf, vbLf).Replace(vbCr, vbLf)
            If c = ControlChars.Lf OrElse Not Char.IsControl(c) Then sb.Append(c)
        Next
        Dim text As String = sb.ToString().Trim()
        Return If(text.Length > maxLength, text.Substring(0, maxLength).Trim(), text)
    End Function
End Class
