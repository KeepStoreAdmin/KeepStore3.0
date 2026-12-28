Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

' GESTIONALE-ASSISTENZA-4. Pagina web della riparazione (stato-riparazione.aspx?c=<codice>, link corto /r/?<codice>), sola lettura.
' Il sito legge soltanto con la routine AssistenzaStatoWeb: decide lei che cosa si puo vedere e fino a quando (docs/ASSISTENZA_CONSEGNA_DB_SCRIPTS.md).
' Mai importi, nomi, telefoni, seriali, operatori o note interne. Provata da Tools/Test-AssistenzaStatoWeb.ps1.
Public NotInheritable Class AssistenzaStatoWeb
    Public Const CodeLength As Integer = 10
    Public Const Consegnata As Integer = -2
    Public Const Ricevuta As Integer = -1
    Public Const InLavorazione As Integer = 1
    Public Const AttesaRicambio As Integer = 2
    Public Const Pronta As Integer = 3
    Public Const AttesaCliente As Integer = 4
    Public Const Rifiutata As Integer = 5

    Private Const CodeAlphabet As String = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
    Private Shared ReadOnly Italiano As CultureInfo = CultureInfo.GetCultureInfo("it-IT")

    Private Sub New()
    End Sub

    ' Valori di ?c= -> il codice se e uno solo, di 10 segni; altrimenti Nothing. Chi lo copia a mano puo scambiare O con 0, I e L con 1.
    Public Shared Function ParseCode(ByVal values As String()) As String
        If values Is Nothing OrElse values.Length <> 1 Then Return Nothing
        Dim code As String = If(values(0), String.Empty).Trim().ToUpperInvariant().Replace("O"c, "0"c).Replace("I"c, "1"c).Replace("L"c, "1"c)
        If code.Length <> CodeLength Then Return Nothing
        For Each ch As Char In code
            If CodeAlphabet.IndexOf(ch) < 0 Then Return Nothing
        Next
        Return code
    End Function

    ' Due tabelle: la riparazione (nessuna riga = codice sbagliato, scaduto o di un'altra azienda) e i suoi passi. Gli errori del database escono.
    Public Shared Function Read(ByVal connectionString As String, ByVal companyId As Integer, ByVal code As String) As DataSet
        Dim data As New DataSet()
        Using connection As New MySqlConnection(connectionString)
            Using command As New MySqlCommand("CALL AssistenzaStatoWeb(@azienda, @codice)", connection)
                command.CommandTimeout = 10
                command.Parameters.Add("@azienda", MySqlDbType.Int32).Value = companyId
                command.Parameters.Add("@codice", MySqlDbType.VarChar, CodeLength).Value = code
                Using adapter As New MySqlDataAdapter(command)
                    adapter.Fill(data)
                End Using
            End Using
        End Using
        Return data
    End Function

    Public Shared Function StateName(ByVal state As Integer) As String
        Select Case state
            Case Ricevuta : Return "Ricevuta"
            Case InLavorazione : Return "In lavorazione"
            Case AttesaRicambio : Return "In attesa di un ricambio"
            Case Pronta : Return "Pronta"
            Case AttesaCliente : Return "Aspettiamo una tua risposta"
            Case Rifiutata : Return "Non riparata, come hai scelto"
            Case Consegnata : Return "Consegnata"
        End Select
        Return "Aggiornata"
    End Function

    ' Che cosa significa per il cliente, in una frase. outcome: 1 riparata, 2 non riparata, 0 non si sa (consegne di prima).
    Public Shared Function StateText(ByVal state As Integer, ByVal outcome As Integer) As String
        Select Case state
            Case Ricevuta : Return "L'abbiamo presa in carico. Qui trovi le novità."
            Case InLavorazione : Return "Ci stiamo lavorando."
            Case AttesaRicambio : Return "Aspettiamo un pezzo per andare avanti."
            Case Pronta : Return "Puoi venire a ritirarla. Porta con te il tagliando."
            Case AttesaCliente : Return "Per andare avanti ci serve il tuo sì: contattaci."
            Case Rifiutata : Return "Puoi venire a ritirarla. Porta con te il tagliando."
            Case Consegnata
                If outcome = 1 Then Return "Riparata e consegnata."
                If outcome = 2 Then Return "Consegnata senza riparazione."
                Return "Ti è stata riconsegnata."
        End Select
        Return String.Empty
    End Function

    ' La data prevista si mostra solo se serve ancora: riparazione da finire e giorno non passato.
    Public Shared Function ShowsExpected(ByVal state As Integer, ByVal expected As Object, ByVal today As Date) As Boolean
        If expected Is Nothing OrElse Convert.IsDBNull(expected) Then Return False
        If state = Pronta OrElse state = Rifiutata OrElse state = Consegnata Then Return False
        Return Convert.ToDateTime(expected, CultureInfo.InvariantCulture).Date >= today.Date
    End Function

    Public Shared Function DayText(ByVal value As Object) As String
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return String.Empty
        Return Convert.ToDateTime(value, CultureInfo.InvariantCulture).ToString("d MMMM yyyy", Italiano)
    End Function

    Private Shared Function ShortDay(ByVal value As Object) As String
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return String.Empty
        Return Convert.ToDateTime(value, CultureInfo.InvariantCulture).ToString("d MMM yyyy", Italiano)
    End Function

    Private Shared Function IntOf(ByVal row As DataRow, ByVal name As String) As Integer
        If row.IsNull(name) Then Return 0
        Return Convert.ToInt32(row(name), CultureInfo.InvariantCulture)
    End Function

    Private Shared Function Riga(ByVal name As String, ByVal value As String) As String
        If String.IsNullOrEmpty(value) Then Return String.Empty
        Return "<div class=""ks-rip-dato""><dt>" & HttpUtility.HtmlEncode(name) & "</dt><dd>" & HttpUtility.HtmlEncode(value) & "</dd></div>"
    End Function

    Private Shared Function TextOf(ByVal value As Object) As String
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return String.Empty
        Return Convert.ToString(value, CultureInfo.InvariantCulture).Trim()
    End Function

    Public Shared Function NumberText(ByVal job As DataRow) As String
        Return IntOf(job, "Numero").ToString(CultureInfo.InvariantCulture) & "/" & IntOf(job, "Anno").ToString(CultureInfo.InvariantCulture)
    End Function

    ' Le quattro tappe che il cliente capisce: 1 ricevuta, 2 in lavorazione, 3 pronta, 4 consegnata.
    Public Shared Function StageOf(ByVal state As Integer) As Integer
        Select Case state
            Case Ricevuta : Return 1
            Case Pronta, Rifiutata : Return 3
            Case Consegnata : Return 4
        End Select
        Return 2
    End Function

    Private Shared Function Icon(ByVal name As String) As String
        Dim shape As String = String.Empty
        Select Case name
            Case "fatto" : shape = "<path d=""M5 12.5l4.5 4.5L19 7.5""/>"
            Case "tempo" : shape = "<circle cx=""12"" cy=""12"" r=""9""/><path d=""M12 7v5.5l3.5 2""/>"
            Case "domanda" : shape = "<circle cx=""12"" cy=""12"" r=""9""/><path d=""M9.5 9.5a2.5 2.5 0 1 1 3.7 2.2c-.8.4-1.2 1-1.2 1.8M12 16.6v.1""/>"
            Case "whatsapp" : shape = "<path d=""M12 3a9 9 0 0 0-7.7 13.6L3 21l4.5-1.2A9 9 0 1 0 12 3z""/><path d=""M9 8.5c0 3.5 3 6.5 6.5 6.5l.8-1.8-2-1-1 .9a6 6 0 0 1-2.4-2.4l.9-1-1-2z""/>"
            Case "telefono" : shape = "<path d=""M6 3h4l1.5 5-2.3 1.6a12 12 0 0 0 5.2 5.2L16 12.5l5 1.5v4a2 2 0 0 1-2 2A16 16 0 0 1 4 5a2 2 0 0 1 2-2z""/>"
            Case "posta" : shape = "<rect x=""3"" y=""5"" width=""18"" height=""14"" rx=""2""/><path d=""M4 7l8 6 8-6""/>"
        End Select
        Return "<svg class=""ks-rip-icona"" viewBox=""0 0 24 24"" aria-hidden=""true"" focusable=""false"">" & shape & "</svg>"
    End Function

    ' HTML della riparazione; ogni testo del database passa da HtmlEncode. L'ultimo passo sta in alto.
    Public Shared Function Render(ByVal job As DataRow, ByVal steps As DataTable, ByVal today As Date) As String
        Dim state As Integer = IntOf(job, "Stato")
        Dim outcome As Integer = IntOf(job, "Esito")
        Dim html As New StringBuilder()
        html.Append("<div class=""ks-rip-fascia""><h1 class=""ks-rip-titolo""><span>Riparazione n.</span> ").Append(HttpUtility.HtmlEncode(NumberText(job))).Append("</h1>")
        Dim oggetto As String = TextOf(job("Oggetto"))
        If oggetto.Length > 0 Then html.Append("<p class=""ks-rip-oggetto"">").Append(HttpUtility.HtmlEncode(oggetto)).Append("</p>")
        html.Append("</div>")

        Dim waits As Boolean = state = AttesaCliente
        Dim good As Boolean = state = Pronta OrElse (state = Consegnata AndAlso outcome <> 2)
        html.Append("<section class=""ks-rip-scheda ks-rip-stato"" aria-label=""A che punto è""><div class=""ks-rip-stato__testa""><span class=""ks-rip-stato__segno").Append(If(good, " ks-rip-stato__segno--bene", String.Empty)).Append(""">")
        html.Append(Icon(If(good, "fatto", If(waits, "domanda", "tempo")))).Append("</span><div><p class=""ks-rip-stato__nome"">").Append(HttpUtility.HtmlEncode(StateName(state))).Append("</p>")
        Dim spiega As String = StateText(state, outcome)
        If spiega.Length > 0 Then html.Append("<p class=""ks-rip-stato__testo"">").Append(HttpUtility.HtmlEncode(spiega)).Append("</p>")
        html.Append("</div></div><ol class=""ks-rip-tappe"">")
        Dim names As String() = {"Ricevuta", "In lavorazione", If(state = Rifiutata OrElse outcome = 2, "Da ritirare", "Pronta"), "Consegnata"}
        Dim stage As Integer = StageOf(state)
        For i As Integer = 1 To names.Length
            Dim done As Boolean = i < stage OrElse stage = names.Length
            html.Append("<li class=""ks-rip-tappa").Append(If(done, " ks-rip-tappa--fatta", String.Empty)).Append(If(i = stage, " ks-rip-tappa--ora"" aria-current=""step"">", """>"))
            html.Append("<span class=""ks-rip-tappa__segno"">").Append(If(done, Icon("fatto"), i.ToString(CultureInfo.InvariantCulture))).Append("</span>").Append(names(i - 1)).Append("</li>")
        Next
        html.Append("</ol></section>")

        html.Append("<dl class=""ks-rip-scheda ks-rip-dati"">").Append(Riga("Ricevuta il", ShortDay(job("Ricevuta"))))
        If ShowsExpected(state, job("Prevista"), today) Then html.Append(Riga("Prevista per il", ShortDay(job("Prevista"))))
        html.Append(Riga("Consegnata il", ShortDay(job("Consegnata")))).Append(Riga("Garanzia fino al", ShortDay(job("GaranziaFino")))).Append("</dl>")

        If steps IsNot Nothing AndAlso steps.Rows.Count > 0 Then
            html.Append("<section class=""ks-rip-scheda""><h2 class=""ks-rip-sotto"">Che cosa è successo</h2><ol class=""ks-rip-passi"" reversed=""reversed"">")
            For i As Integer = steps.Rows.Count - 1 To 0 Step -1
                Dim passo As DataRow = steps.Rows(i)
                html.Append("<li class=""ks-rip-passo""><span class=""ks-rip-passo__nome"">").Append(HttpUtility.HtmlEncode(StateName(IntOf(passo, "Stato")))).Append("</span>")
                html.Append("<span class=""ks-rip-passo__data"">").Append(HttpUtility.HtmlEncode(DayText(passo("Quando")))).Append("</span>")
                If Not passo.IsNull("Nota") Then html.Append("<span class=""ks-rip-passo__nota"">").Append(HttpUtility.HtmlEncode(Convert.ToString(passo("Nota"), CultureInfo.InvariantCulture))).Append("</span>")
                html.Append("</li>")
            Next
            html.Append("</ol></section>")
        End If
        Return html.ToString()
    End Function

    ' Come si raggiunge il negozio: WhatsApp per primo. Un recapito che manca, o scritto male, non ha il suo tasto.
    Public Shared Function Contacts(ByVal whatsapp As String, ByVal phone As String, ByVal email As String, ByVal number As String) As String
        Dim html As New StringBuilder()
        Dim chat As String = KeepStoreShareLinks.WhatsAppChatUrl(whatsapp, If(String.IsNullOrEmpty(number), "Buongiorno, vorrei informazioni su una riparazione.", "Buongiorno, vorrei informazioni sulla riparazione n. " & number & "."))
        If chat.Length > 0 Then html.Append("<a class=""ks-rip-tasto ks-rip-tasto--whatsapp"" target=""_blank"" rel=""noopener noreferrer"" href=""").Append(HttpUtility.HtmlAttributeEncode(chat)).Append(""">").Append(Icon("whatsapp")).Append("Scrivici su WhatsApp</a>")
        Dim cifre As New StringBuilder()
        For Each ch As Char In If(phone, String.Empty)
            If (ch >= "0"c AndAlso ch <= "9"c) OrElse (ch = "+"c AndAlso cifre.Length = 0) Then cifre.Append(ch)
        Next
        If cifre.Length >= 6 Then html.Append("<a class=""ks-rip-tasto"" href=""tel:").Append(cifre.ToString()).Append(""">").Append(Icon("telefono")).Append("Chiama</a>")
        Dim posta As String = If(email, String.Empty).Trim()
        If posta.IndexOf("@"c) > 0 AndAlso posta.IndexOfAny(New Char() {" "c, ","c, ";"c, "?"c, "&"c}) < 0 Then html.Append("<a class=""ks-rip-tasto"" href=""mailto:").Append(HttpUtility.HtmlAttributeEncode(posta)).Append(""">").Append(Icon("posta")).Append("E-mail</a>")
        If html.Length = 0 Then Return String.Empty
        Return "<section class=""ks-rip-scheda""><h2 class=""ks-rip-sotto"">Hai una domanda?</h2><div class=""ks-rip-recapiti"">" & html.ToString() & "</div></section>"
    End Function

    ' Nome e indirizzo del negozio in fondo alla pagina.
    Public Shared Function Address(ByVal companyName As String, ByVal profile As StorefrontCompanyLegalProfile) As String
        Dim parts As New List(Of String)()
        If TextOf(companyName).Length > 0 Then parts.Add(TextOf(companyName))
        If profile IsNot Nothing Then
            Dim operational As Boolean = TextOf(profile.OperationalAddress).Length > 0 AndAlso TextOf(profile.OperationalCity).Length > 0
            Dim street As String = TextOf(If(operational, profile.OperationalAddress, profile.RegisteredAddress))
            Dim city As String = TextOf(If(operational, profile.OperationalCity, profile.RegisteredCity))
            If street.Length > 0 AndAlso city.Length > 0 Then parts.Add(street & ", " & city)
        End If
        If parts.Count = 0 Then Return String.Empty
        Return "<p class=""ks-rip-piede"">" & HttpUtility.HtmlEncode(String.Join(" - ", parts.ToArray())) & "</p>"
    End Function
End Class
