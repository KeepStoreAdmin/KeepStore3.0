Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Text
Imports System.Web

' ORDER-WITHDRAWAL-PRINT-1A. Foglio stampabile del reso: istruzioni illustrate, etichetta con l'indirizzo e tagliando da mettere nel pacco.
' Solo testo gia pronto in ingresso: qui nessuna lettura, nessuna regola del recesso. Ogni valore esce codificato da T().
Public NotInheritable Class WithdrawalSheetProduct
    Public Property Code As String = String.Empty
    Public Property Description As String = String.Empty
    Public Property Quantity As String = String.Empty
End Class

Public NotInheritable Class WithdrawalSheetData
    Public Property LogoUrl As String = String.Empty
    Public Property LogoAlt As String = String.Empty
    Public Property CompanyName As String = String.Empty
    Public Property CompanyRows As New List(Of String)()
    Public Property SupportEmail As String = String.Empty
    Public Property Reference As String = String.Empty
    Public Property OrderText As String = String.Empty
    Public Property SentAt As DateTime
    Public Property Products As New List(Of WithdrawalSheetProduct)()
    ' Righe separate da vbLf. Vuoto = il negozio non ha un indirizzo di reso: niente etichetta.
    Public Property ReturnAddress As String = String.Empty
    Public Property CostText As String = String.Empty
    Public Property Declaration As String = String.Empty
End Class

Public NotInheritable Class KeepStoreWithdrawalSheet
    ' Il tagliando non si deve mai dividere fra due pagine: poche righe corte, l'elenco intero sta nel primo foglio.
    Private Const SlipLines As Integer = 6
    Private Const SlipDescriptionLength As Integer = 70

    Private Shared ReadOnly Icons As String() = {
        "<svg viewBox=""0 0 120 84"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M10 32l24-10 24 10v28L34 70 10 60z"" fill=""#fff""/><path d=""M10 32l24 10 24-10M34 42v28"" /><path d=""M22 27l24 10v9"" /><path d=""M66 60c10 6 14-6 6-10s-2-14 6-10"" /><path d=""M78 36v8h8v-8zM80 36v-4M84 36v-4"" fill=""#e4e4e4""/><path d=""M98 24l5 5 9-10M98 45l5 5 9-10M98 66l5 5 9-10""/></svg>",
        "<svg viewBox=""0 0 120 84"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M22 34v38h76V34""/><path d=""M22 34L8 22M98 34l14-12""/><rect x=""44"" y=""40"" width=""32"" height=""24"" rx=""2"" fill=""#fff""/><g fill=""#e4e4e4""><circle cx=""33"" cy=""44"" r=""6""/><circle cx=""33"" cy=""60"" r=""6""/><circle cx=""87"" cy=""44"" r=""6""/><circle cx=""87"" cy=""60"" r=""6""/></g><path d=""M44 30c4-6 8 0 12-6s8 0 12-6 6 2 8 2""/></svg>",
        "<svg viewBox=""0 0 120 84"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M24 46v28h72V46""/><path d=""M24 46L10 36M96 46l14-10""/><rect x=""44"" y=""6"" width=""32"" height=""34"" rx=""2"" fill=""#e4e4e4""/><path d=""M50 14h20M50 21h12""/><path d=""M51 28v6M55 28v6M60 28v6M64 28v6M69 28v6"" stroke-width=""2""/><path d=""M60 48v16M53 58l7 7 7-7""/></svg>",
        "<svg viewBox=""0 0 120 84"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><rect x=""16"" y=""12"" width=""88"" height=""60"" rx=""2"" fill=""#fff""/><g fill=""#9a9a9a"" stroke=""none""><rect x=""16"" y=""37"" width=""88"" height=""10""/><rect x=""16"" y=""12"" width=""9"" height=""60""/><rect x=""95"" y=""12"" width=""9"" height=""60""/></g><rect x=""16"" y=""12"" width=""88"" height=""60"" rx=""2""/><path d=""M16 42h88"" stroke-dasharray=""3 4"" stroke-width=""1.4""/></svg>",
        "<svg viewBox=""0 0 120 84"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M14 30L60 12l46 18v36L60 80 14 66z"" fill=""#fff""/><path d=""M14 30l46 16 46-16M60 46v34""/><path d=""M68 53l30-10v18l-30 10z"" fill=""#e4e4e4""/><path d=""M73 57l12-4M73 63l18-6"" stroke-width=""2""/><path d=""M22 44l20 7v13l-20-7z"" stroke-dasharray=""3 3""/><path d=""M20 42l24 25M44 49L20 60"" stroke-width=""2.8""/></svg>",
        "<svg viewBox=""0 0 120 84"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.4"" stroke-linecap=""round"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M8 22h50v40H8z"" fill=""#e4e4e4""/><path d=""M58 34h16l10 13v15H58z"" fill=""#fff""/><circle cx=""24"" cy=""64"" r=""7"" fill=""#fff""/><circle cx=""70"" cy=""64"" r=""7"" fill=""#fff""/><path d=""M92 10h20v34l-4-3-3 3-3-3-3 3-3-3-4 3z"" fill=""#fff""/><path d=""M97 22l4 4 7-8""/></svg>"
    }
    Private Const UpIcon As String = "<svg viewBox=""0 0 40 40"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""3"" aria-hidden=""true""><path d=""M13 30V8M6 15l7-8 7 8M28 30V8M21 15l7-8 7 8M5 35h30""/></svg>"
    Private Const FragileIcon As String = "<svg viewBox=""0 0 40 40"" fill=""none"" stroke=""#1a1a1a"" stroke-width=""2.6"" stroke-linejoin=""round"" aria-hidden=""true""><path d=""M11 5h18l-2 13c-1 5-4 7-7 7s-6-2-7-7zM20 25v9M12 35h16M21 5l-3 6 5 3-3 5""/></svg>"

    ' Code 128: larghezze di barre e spazi dei simboli 0-105, poi la fine.
    Private Shared ReadOnly Symbols As String() = ("212222 222122 222221 121223 121322 131222 122213 122312 132212 221213 221312 231212 112232 122132 122231 113222 123122 123221 223211 221132 221231 213212 223112 312131 311222 321122 321221 312212 322112 322211 212123 212321 232121 111323 131123 131321 112313 132113 132311 211313 231113 231311 112133 112331 132131 113123 113321 133121 313121 211331 231131 213113 213311 213131 311123 311321 331121 312113 312311 332111 314111 221411 431111 111224 111422 121124 121421 141122 141221 112214 112412 122114 122411 142112 142211 241211 221114 413111 241112 134111 111242 121142 121241 114212 124112 124211 411212 421112 421211 212141 214121 412121 111143 111341 131141 114113 114311 411113 411311 113141 114131 311141 411131 211412 211214 211232 2331112").Split(" "c)

    Private Sub New()
    End Sub

    Public Shared Function ShipBy(ByVal sentAt As DateTime) As DateTime
        Return sentAt.Date.AddDays(14)
    End Function

    Public Shared Function Html(ByVal data As WithdrawalSheetData) As String
        If data Is Nothing Then Return String.Empty
        Dim hasAddress As Boolean = Not String.IsNullOrWhiteSpace(data.ReturnAddress)
        Dim mail As String = T(data.SupportEmail)
        Dim code As String = BarcodeHtml(data.Reference)
        Dim sb As New StringBuilder()
        sb.Append("<div class=""ks-sheet"">")

        sb.Append("<div class=""ks-sheet__brand"">")
        If Not String.IsNullOrEmpty(data.LogoUrl) Then sb.Append("<img src=""").Append(T(data.LogoUrl)).Append(""" alt=""").Append(T(data.LogoAlt)).Append(""" />")
        sb.Append("<div class=""ks-sheet__company""><b>").Append(T(data.CompanyName)).Append("</b>")
        For Each row As String In data.CompanyRows
            sb.Append("<br />").Append(T(row))
        Next
        If mail.Length > 0 Then sb.Append("<br />").Append(mail)
        sb.Append("</div></div>")

        sb.Append("<div class=""ks-sheet__top""><div><div class=""ks-sheet__title"">Foglio per il reso</div><p>Segui i sei passi, poi ritaglia dal foglio successivo ").Append(If(hasAddress, "etichetta e tagliando", "il tagliando")).Append(". Stampa solo sul fronte.</p></div>")
        sb.Append("<div class=""ks-sheet__code"">").Append(code).Append("</div></div>")
        sb.Append("<div class=""ks-sheet__facts"">")
        AppendFact(sb, "Numero del reso", data.Reference, "")
        AppendFact(sb, "Ordine", data.OrderText, "")
        AppendFact(sb, "Recesso inviato il", DateText(data.SentAt), "")
        AppendFact(sb, "Spedisci entro il", DateText(ShipBy(data.SentAt)), " ks-sheet__fact--strong")
        sb.Append("</div>")

        sb.Append("<div class=""ks-sheet__heading"">Che cosa restituisci</div>")
        If data.Products.Count > 0 Then
            AppendProducts(sb, data.Products, data.Products.Count, 0)
        Else
            sb.Append("<p>I prodotti che hai indicato nella dichiarazione, riportata in fondo.</p>")
        End If

        sb.Append("<div class=""ks-sheet__heading"">Come preparare il pacco</div><ol class=""ks-sheet__steps"">")
        AppendStep(sb, 1, "Raccogli tutto", "Prodotto, accessori, manuali ed eventuali omaggi. Se hai ancora la confezione originale, ti consigliamo di usarla.")
        AppendStep(sb, 2, "Proteggi", "Scatola rigida, un po' pi&ugrave; grande del prodotto. Circa 5 cm di carta o pluriball per lato: scuotendola non deve muoversi nulla.")
        AppendStep(sb, 3, "Metti dentro il tagliando", "Ritaglia il <b>tagliando</b> e appoggialo sopra il prodotto. Ci fa riconoscere subito il tuo reso.")
        AppendStep(sb, 4, "Chiudi con il nastro ad H", "Nastro largo da pacchi lungo l'apertura e sui due bordi, sopra e sotto. Meglio evitare spago e nastro da ufficio.")
        If hasAddress Then
            AppendStep(sb, 5, "Incolla l'etichetta", "Togli o copri le etichette vecchie. Incolla l'<b>etichetta</b> sul lato pi&ugrave; grande, senza coprire quella del corriere.")
        Else
            AppendStep(sb, 5, "Scrivi l'indirizzo", "Togli o copri le etichette vecchie. Prima di spedire chiedici l'indirizzo per la restituzione" & If(mail.Length > 0, ": " & mail, "") & ".")
        End If
        AppendStep(sb, 6, "Spedisci e conserva la ricevuta", "Affida il pacco a un corriere o alla posta. Tieni la prova di spedizione fino al rimborso.")
        sb.Append("</ol>")

        sb.Append("<div class=""ks-sheet__notes"">")
        sb.Append("<p><b>Non hai ancora ricevuto i prodotti?</b> Non c'&egrave; ancora niente da spedire").Append(If(mail.Length > 0, ": scrivici a " & mail & ", ti diciamo come fare.", ": scrivici e ti diciamo come fare.")).Append("</p>")
        sb.Append("<p><b>Spedizione:</b> ").Append(T(data.CostText)).Append("</p>")
        sb.Append("<p><b>Prima di chiudere il pacco:</b> se il prodotto conserva tuoi dati o account, cancellali. Se contiene batterie danneggiate o liquidi che perdono, non spedirlo: scrivici prima.</p>")
        sb.Append("<p><b>Rimborso:</b> entro 14 giorni dal recesso, con lo stesso mezzo di pagamento, salvo diverso accordo. Possiamo trattenerlo finch&eacute; non riceviamo i prodotti o la prova che li hai spediti.</p>")
        sb.Append("</div>")

        sb.Append("<div class=""ks-sheet__cuts"">")
        If hasAddress Then sb.Append(LabelHtml(data))
        sb.Append(SlipHtml(data, code))
        sb.Append("</div>")

        sb.Append("<div class=""ks-sheet__heading"">Resta a te: testo della dichiarazione</div><div class=""ks-sheet__declaration"">").Append(T(data.Declaration)).Append("</div>")
        Return sb.Append("</div>").ToString()
    End Function

    ' Fuori dal pacco: solo l'indirizzo di reso e il numero. Il mittente lo scrive a mano chi spedisce.
    Private Shared Function LabelHtml(ByVal data As WithdrawalSheetData) As String
        Return "<section class=""ks-sheet__cut ks-sheet__cut--label""><div class=""ks-sheet__cut-title"">ETICHETTA: ritaglia e incolla FUORI dal pacco</div><div class=""ks-sheet__cut-body""><div>" &
               "<div class=""ks-sheet__small"">DESTINATARIO</div><div class=""ks-sheet__to"">" & T(data.CompanyName) & "<br />" & T(data.ReturnAddress.Replace(vbCr, "").Trim()).Replace(vbLf, "<br />") & "</div>" &
               "<div class=""ks-sheet__small"">MITTENTE (scrivi nome e indirizzo)</div><div class=""ks-sheet__write""></div><div class=""ks-sheet__write""></div></div>" &
               "<div class=""ks-sheet__code""><span class=""ks-sheet__small"">Reso n.</span><br />" & T(data.Reference) & "<div class=""ks-sheet__signs""><span>" & UpIcon & "Lato alto</span><span>" & FragileIcon & "&#9744; Fragile</span></div></div></div>" &
               "<p class=""ks-sheet__small"">Questa etichetta non paga la spedizione: il corriere aggiunge la sua.</p></section>"
    End Function

    Private Shared Function SlipHtml(ByVal data As WithdrawalSheetData, ByVal code As String) As String
        Dim sb As New StringBuilder("<section class=""ks-sheet__cut ks-sheet__cut--slip""><div class=""ks-sheet__cut-title"">TAGLIANDO: ritaglia e metti DENTRO il pacco</div><div class=""ks-sheet__cut-body""><div><b>Reso ")
        sb.Append(T(data.Reference)).Append("</b><br />Ordine ").Append(T(data.OrderText))
        If data.Products.Count > 0 Then
            Dim shown As Integer = Math.Min(data.Products.Count, SlipLines)
            AppendProducts(sb, data.Products, shown, SlipDescriptionLength)
            Dim others As Integer = data.Products.Count - shown
            If others > 0 Then sb.Append("<p class=""ks-sheet__small"">").Append(If(others = 1, "e un altro prodotto", "e altri " & others.ToString(CultureInfo.InvariantCulture) & " prodotti")).Append("</p>")
        Else
            sb.Append("<p class=""ks-sheet__small"">Prodotti: quelli indicati nella dichiarazione.</p>")
        End If
        Return sb.Append("</div><div class=""ks-sheet__code"">").Append(code).Append("</div></div></section>").ToString()
    End Function

    Private Shared Sub AppendFact(ByVal sb As StringBuilder, ByVal name As String, ByVal value As String, ByVal extraClass As String)
        sb.Append("<div class=""ks-sheet__fact").Append(extraClass).Append("""><span>").Append(name).Append("</span><b>").Append(T(value)).Append("</b></div>")
    End Sub

    ' text e gia HTML scritto qui dentro, mai un valore del cliente.
    Private Shared Sub AppendStep(ByVal sb As StringBuilder, ByVal number As Integer, ByVal title As String, ByVal text As String)
        sb.Append("<li class=""ks-sheet__step"">").Append(Icons(number - 1)).Append("<div class=""ks-sheet__step-title""><span>").Append(number.ToString(CultureInfo.InvariantCulture)).Append("</span>").Append(title).Append("</div><p>").Append(text).Append("</p></li>")
    End Sub

    Private Shared Sub AppendProducts(ByVal sb As StringBuilder, ByVal products As List(Of WithdrawalSheetProduct), ByVal count As Integer, ByVal maximumLength As Integer)
        sb.Append("<table class=""ks-sheet__products"">")
        For i As Integer = 0 To count - 1
            Dim name As String = If(products(i).Description, String.Empty)
            If maximumLength > 0 AndAlso name.Length > maximumLength Then name = name.Substring(0, maximumLength).TrimEnd() & "..."
            sb.Append("<tr><td>").Append(T(name)).Append("<small>").Append(T(products(i).Code)).Append("</small></td><td>").Append(T(products(i).Quantity)).Append(" pz</td></tr>")
        Next
        sb.Append("</table>")
    End Sub

    Private Shared Function BarcodeHtml(ByVal value As String) As String
        Dim text As String = T(value)
        If String.IsNullOrEmpty(value) OrElse value.Length > 20 Then Return text
        Dim codes As New List(Of Integer)()
        Dim sum As Integer = 104
        codes.Add(104)
        For i As Integer = 0 To value.Length - 1
            Dim symbol As Integer = AscW(value(i)) - 32
            If symbol < 0 OrElse symbol > 94 Then Return text
            codes.Add(symbol)
            sum += (i + 1) * symbol
        Next
        codes.Add(sum Mod 103)
        codes.Add(106)
        Dim x As Integer = 10
        Dim path As New StringBuilder()
        For Each symbolCode As Integer In codes
            Dim widths As String = Symbols(symbolCode)
            For i As Integer = 0 To widths.Length - 1
                Dim width As Integer = AscW(widths(i)) - 48
                If i Mod 2 = 0 Then path.Append("M").Append(x).Append(" 0h").Append(width).Append("v40h-").Append(width).Append("z")
                x += width
            Next
        Next
        Return "<svg class=""ks-sheet__barcode"" viewBox=""0 0 " & (x + 10).ToString(CultureInfo.InvariantCulture) & " 40"" preserveAspectRatio=""none"" shape-rendering=""crispEdges"" aria-hidden=""true""><path class=""ks-sheet__bars"" d=""" & path.ToString() & """/></svg>" & text
    End Function

    Private Shared Function DateText(ByVal value As DateTime) As String
        Return value.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture)
    End Function

    Private Shared Function T(ByVal value As String) As String
        Return HttpUtility.HtmlEncode(If(value, String.Empty))
    End Function
End Class
