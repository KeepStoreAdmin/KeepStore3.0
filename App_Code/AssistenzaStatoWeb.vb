Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization
Imports System.Text
Imports System.Web
Imports MySql.Data.MySqlClient

' GESTIONALE-ASSISTENZA-3E. Pagina web della riparazione (stato-riparazione.aspx?c=<codice del QR o del link>), sola lettura.
' Il sito legge soltanto con la routine AssistenzaStatoWeb: decide lei che cosa si puo vedere e fino a quando (docs/ASSISTENZA_CONSEGNA_DB_SCRIPTS.md).
' Mai importi, nomi, telefoni, seriali, operatori o note interne. Provata da Tools/Test-AssistenzaStatoWeb.ps1.
Public NotInheritable Class AssistenzaStatoWeb
    Public Const CodeLength As Integer = 32
    Public Const Consegnata As Integer = -2
    Public Const Ricevuta As Integer = -1
    Public Const InLavorazione As Integer = 1
    Public Const AttesaRicambio As Integer = 2
    Public Const Pronta As Integer = 3
    Public Const AttesaCliente As Integer = 4
    Public Const Rifiutata As Integer = 5

    Private Shared ReadOnly Italiano As CultureInfo = CultureInfo.GetCultureInfo("it-IT")

    Private Sub New()
    End Sub

    ' Valori di ?c= -> il codice se e uno solo, di 32 cifre esadecimali; altrimenti Nothing.
    Public Shared Function ParseCode(ByVal values As String()) As String
        If values Is Nothing OrElse values.Length <> 1 Then Return Nothing
        Dim code As String = If(values(0), String.Empty).Trim().ToUpperInvariant()
        If code.Length <> CodeLength Then Return Nothing
        For Each ch As Char In code
            If Not ((ch >= "0"c AndAlso ch <= "9"c) OrElse (ch >= "A"c AndAlso ch <= "F"c)) Then Return Nothing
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

    Private Shared Function IntOf(ByVal row As DataRow, ByVal name As String) As Integer
        If row.IsNull(name) Then Return 0
        Return Convert.ToInt32(row(name), CultureInfo.InvariantCulture)
    End Function

    Private Shared Function Riga(ByVal name As String, ByVal value As String) As String
        If String.IsNullOrEmpty(value) Then Return String.Empty
        Return "<div class=""ks-rip-dato""><dt>" & HttpUtility.HtmlEncode(name) & "</dt><dd>" & HttpUtility.HtmlEncode(value) & "</dd></div>"
    End Function

    ' HTML della riparazione; ogni testo del database passa da HtmlEncode. L'ultimo passo sta in alto.
    Public Shared Function Render(ByVal job As DataRow, ByVal steps As DataTable, ByVal today As Date) As String
        Dim state As Integer = IntOf(job, "Stato")
        Dim outcome As Integer = IntOf(job, "Esito")
        Dim html As New StringBuilder()
        html.Append("<h1 class=""ks-rip-titolo"">Riparazione n. ").Append(IntOf(job, "Numero").ToString(CultureInfo.InvariantCulture)).Append("/").Append(IntOf(job, "Anno").ToString(CultureInfo.InvariantCulture)).Append("</h1>")
        Dim oggetto As String = Convert.ToString(job("Oggetto"), CultureInfo.InvariantCulture).Trim()
        If oggetto.Length > 0 Then html.Append("<p class=""ks-rip-oggetto"">").Append(HttpUtility.HtmlEncode(oggetto)).Append("</p>")
        html.Append("<section class=""ks-rip-stato"" aria-label=""A che punto è""><p class=""ks-rip-stato__nome"">").Append(HttpUtility.HtmlEncode(StateName(state))).Append("</p>")
        Dim spiega As String = StateText(state, outcome)
        If spiega.Length > 0 Then html.Append("<p class=""ks-rip-stato__testo"">").Append(HttpUtility.HtmlEncode(spiega)).Append("</p>")
        html.Append("</section><dl class=""ks-rip-dati"">")
        html.Append(Riga("Ricevuta il", DayText(job("Ricevuta"))))
        If ShowsExpected(state, job("Prevista"), today) Then html.Append(Riga("Prevista per il", DayText(job("Prevista"))))
        html.Append(Riga("Consegnata il", DayText(job("Consegnata"))))
        html.Append(Riga("Garanzia fino al", DayText(job("GaranziaFino"))))
        html.Append("</dl>")
        If steps IsNot Nothing AndAlso steps.Rows.Count > 0 Then
            html.Append("<h2 class=""ks-rip-sotto"">Tutti i passi</h2><ol class=""ks-rip-passi"" reversed=""reversed"">")
            For i As Integer = steps.Rows.Count - 1 To 0 Step -1
                Dim passo As DataRow = steps.Rows(i)
                html.Append("<li class=""ks-rip-passo""><span class=""ks-rip-passo__nome"">").Append(HttpUtility.HtmlEncode(StateName(IntOf(passo, "Stato")))).Append("</span>")
                html.Append("<span class=""ks-rip-passo__data"">").Append(HttpUtility.HtmlEncode(DayText(passo("Quando")))).Append("</span>")
                If Not passo.IsNull("Nota") Then html.Append("<span class=""ks-rip-passo__nota"">").Append(HttpUtility.HtmlEncode(Convert.ToString(passo("Nota"), CultureInfo.InvariantCulture))).Append("</span>")
                html.Append("</li>")
            Next
            html.Append("</ol>")
        End If
        Return html.ToString()
    End Function

    ' Recapiti del negozio (gia pubblici nel piede del sito); niente se mancano.
    Public Shared Function Contacts(ByVal phone As String, ByVal email As String) As String
        Dim html As New StringBuilder()
        Dim cifre As New StringBuilder()
        For Each ch As Char In If(phone, String.Empty)
            If (ch >= "0"c AndAlso ch <= "9"c) OrElse (ch = "+"c AndAlso cifre.Length = 0) Then cifre.Append(ch)
        Next
        If cifre.Length >= 6 Then html.Append("<a class=""ks-rip-tasto"" href=""tel:").Append(cifre.ToString()).Append(""">Chiama il negozio</a>")
        Dim posta As String = If(email, String.Empty).Trim()
        If posta.IndexOf("@"c) > 0 AndAlso posta.IndexOf(" "c) < 0 Then html.Append("<a class=""ks-rip-tasto ks-rip-tasto--chiaro"" href=""mailto:").Append(HttpUtility.HtmlAttributeEncode(posta)).Append(""">Scrivi un'e-mail</a>")
        Return html.ToString()
    End Function
End Class
