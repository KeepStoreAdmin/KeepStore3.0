Option Strict Off
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Data
Imports System.Globalization
Imports System.Text
Imports System.Web
Imports Microsoft.VisualBasic
Imports MySql.Data.MySqlClient

' PAYPAL-PAYFIRST-EMAIL-SERVER-1A: ingressi che prima la pagina ordine.aspx leggeva dalla sessione.
Public NotInheritable Class OrderConfirmationEmailInputs
    Public Property IvaTipo As Integer
    ' Nothing = indirizzo predefinito.
    Public Property AddressId As Object
    Public Property AddressUtentiId As Object
    Public Property NoteText As String
    Public Property LegacyNoteHtml As String
    Public Property CouponId As Object
    Public Property CouponCode As Object
    ' Invio dal server dopo l'incasso: destinazione e note salvate sul documento, immagini sul sito dell'azienda, pagamento confermato.
    Public Property FromDocument As Boolean
End Class

' Composizione della conferma d'ordine, spostata da ordine.aspx.vb. La ricevuta a video usa gli stessi metodi (Imports OrderConfirmationEmail).
Public NotInheritable Class OrderConfirmationEmail
    Private Sub New()
    End Sub

    Public NotInheritable Class OrderEmailLine
        Public Property Code As String
        Public Property Ean As String
        Public Property Description As String
        Public Property VariantLabel As String
        Public Property Quantity As String
        Public Property UnitPrice As String
        Public Property LineTotal As String
        Public Property ImageUrl As String
        Public Property ImageAlt As String
    End Class

    Public NotInheritable Class OrderEmailBrandData
        Public Property CompanyName As String
        Public Property SupportEmail As String
        Public Property Phone As String
        Public Property SiteUrl As String
        Public Property LogoWeb As String
        Public Property Iban As String
        Public Property SwiftCode As String
        Public Property BankName As String
        Public Property Beneficiary As String
        Public Property AddressLine As String
        Public Property CityLine As String
        Public Property VatNumber As String
        Public Property FiscalCode As String
        Public Property Pec As String
        Public Property Sdi As String
        Public Property AdministrativeRecipient As String
        Public Property WithdrawalAddress As String = String.Empty
        Public Property WithdrawalInfo As List(Of WithdrawalSection)
    End Class

    ' Compone la conferma senza leggere sessione o richiesta. Lancia in caso di rifiuto; fase e codice restano al chiamante per il registro.
    Public Shared Function Build(ByVal conn As MySqlConnection,
                                 ByVal id As Integer,
                                 ByVal documento As String,
                                 ByVal n As Long,
                                 ByVal Descrizione_Coupon As String,
                                 ByVal identity As OrderStorefrontIdentity,
                                 ByVal inputs As OrderConfirmationEmailInputs,
                                 ByRef emailPhase As String,
                                 ByRef emailFailureCode As String) As TenantEmailDeliveryRequest
        Dim connDestAlt As New MySqlConnection
        Try
            emailFailureCode = "ORDER_EMAIL_ACCOUNT_SCOPE_INVALID"
            If Not OrderStorefrontContext.VerifyAccount(conn, Nothing, identity) Then Throw New InvalidOperationException(emailFailureCode)

            emailPhase = "message-build"
            emailFailureCode = "ORDER_EMAIL_BUILD_FAILURE"
            Dim StrCarrello As String = ""
            Dim StrIva As String = ""
            Dim IvaTipo As Integer = inputs.IvaTipo

            If IvaTipo = 1 Then
                StrIva = "*Prezzi Iva Esclusa"
            ElseIf IvaTipo = 2 Then
                StrIva = "*Prezzi Iva Inclusa"
            End If

            Dim cmdTestata As New MySqlCommand
            cmdTestata.Connection = conn
            cmdTestata.CommandType = CommandType.Text
            cmdTestata.CommandText = "SELECT * FROM vdocumenticompleta WHERE id=?id AND AziendeId=?aziendaId AND UtentiId=?utentiId"
            cmdTestata.Parameters.AddWithValue("?id", id)
            cmdTestata.Parameters.AddWithValue("?aziendaId", identity.CompanyId)
            cmdTestata.Parameters.AddWithValue("?utentiId", identity.UtentiId)

            Dim drTestata As MySqlDataReader = cmdTestata.ExecuteReader()
            If Not drTestata.Read() Then
                emailPhase = "persisted-validation"
                emailFailureCode = "ORDER_EMAIL_DOCUMENT_SCOPE_MISSING"
                drTestata.Close()
                Throw New InvalidOperationException(emailFailureCode)
            End If

            Dim Imponibile As String = ""
            Dim SpeseSped As String = ""
            Dim SpeseAss As String = ""
            Dim SpesePag As String = ""
            Dim Iva As String = ""
            Dim Totale As String = ""
            Dim numeroDocumento As String = ""
            Dim dataDocumento As String = ""
            Dim statoDocumento As String = ""
            Dim clienteRiepilogo As String = ""
            Dim recapitiRiepilogo As String = ""
            Dim indirizzoAlternativo As String = ""
            Dim pagamentoDescrizione As String = ""
            Dim pagamentoInformazioni As String = ""
            Dim spedizioneDescrizione As String = ""
            Dim spedizioneInformazioni As String = ""
            Dim dataDocumentoDisplay As String = ""
            Dim righeOrdine As New List(Of OrderEmailLine)()
            Dim emailBrand As OrderEmailBrandData = Nothing
            Dim recipientName As String = ""
            Dim recipientEmail As String = ""
            Dim receiptAziendaId As Integer = 0

            If drTestata.HasRows Then
                receiptAziendaId = Convert.ToInt32(drTestata("AziendeId"), CultureInfo.InvariantCulture)
                recipientName = DbText(drTestata, "cognomenome")
                recipientEmail = DbText(drTestata, "Email")
                numeroDocumento = DbText(drTestata, "NDocumento")
                dataDocumento = KeepStoreDates.IsoText(drTestata.Item("DataDocumento"))
                dataDocumentoDisplay = FormatDocumentDate(dataDocumento)
                clienteRiepilogo = JoinNonEmpty(" - ",
                                               JoinNonEmpty(", ", DbText(drTestata, "RagioneSociale"), DbText(drTestata, "cognomenome")),
                                               JoinNonEmpty(", ", DbText(drTestata, "Indirizzo"), DbText(drTestata, "citta"), DbText(drTestata, "Cap"), DbText(drTestata, "provincia")),
                                               JoinNonEmpty(", ", "Codice: " & DbText(drTestata, "codice"), "P.Iva: " & DbText(drTestata, "piva"), "C.F: " & DbText(drTestata, "codicefiscale")))
                recapitiRiepilogo = JoinNonEmpty(" - ",
                                                JoinNonEmpty(", ", "Tel: " & DbText(drTestata, "Telefono"), "Fax: " & DbText(drTestata, "Fax")),
                                                JoinNonEmpty(", ", "Cell: " & DbText(drTestata, "Cellulare"), "Email: " & DbText(drTestata, "Email")))
                statoDocumento = JoinNonEmpty(" - ", DbText(drTestata, "StatiDescrizione1"), DbText(drTestata, "StatiDescrizione2"))
                spedizioneDescrizione = DbText(drTestata, "VettoriDescrizione")
                spedizioneInformazioni = DbText(drTestata, "VettoriInformazioni")
                pagamentoDescrizione = DbText(drTestata, "PagamentiTipoDescrizione")
                pagamentoInformazioni = DbText(drTestata, "PagamentiTipoInformazioni")

                StrCarrello = "<br><br><table cellpadding=3 cellspacing=3  border=0 bordercolor=silver style='font-family:arial;font-size:9pt;'>" &
                        "<tr><td bgcolor=whitesmoke><b>" & documento & ":</td><td colspan=2><b>n° " & drTestata.Item("NDocumento") & " del " & KeepStoreDates.ShortDate(drTestata.Item("DataDocumento")) & "</td></tr>" &
                        "<tr><td bgcolor=whitesmoke valign=top>Cliente:</td><td>" & drTestata.Item("RagioneSociale") & "<br>" & drTestata.Item("Indirizzo") & "<br>" & drTestata.Item("citta") & "<br>" & drTestata.Item("Cap") & " " & drTestata.Item("provincia") & "</td><td>" & drTestata.Item("cognomenome") & "<br>Codice: " & drTestata.Item("codice") & "<br>P.Iva: " & drTestata.Item("piva") & "<br>C.F: " & drTestata.Item("codicefiscale") & "</td></tr>" &
                        "<tr><td bgcolor=whitesmoke valign=top>Recapiti:</td><td>Tel: " & drTestata.Item("Telefono") & "<br>Fax: " & drTestata.Item("Fax") & "</td><td>Cell: " & drTestata.Item("Cellulare") & "<br>Email: " & drTestata.Item("Email") & "</td></tr>"

                ' Prelevo la destinazione alternativa
                connDestAlt.ConnectionString = ConfigurationManager.ConnectionStrings("EntropicConnectionString").ConnectionString
                connDestAlt.Open()

                Dim RagioneSocialeA As String = ""
                Dim NomeA As String = ""
                Dim Indirizzo2 As String = ""
                Dim Citta2 As String = ""
                Dim Provincia2 As String = ""
                Dim Cap2 As String = ""

                Dim SQL As String = "SELECT * FROM utentiindirizzi where utenteid = ?UtentIId"
                Dim cmd As New MySqlCommand()
                cmd.Connection = connDestAlt
                cmd.CommandType = CommandType.Text

                If IsNothing(inputs.AddressId) Then
                    SQL &= " AND PREDEFINITO = 1"
                Else
                    SQL &= " AND ID = ?id"
                    cmd.Parameters.AddWithValue("?id", inputs.AddressId)
                End If

                cmd.CommandText = SQL
                cmd.Parameters.AddWithValue("?UtentIId", If(inputs.AddressUtentiId, DBNull.Value))

                ' Dal server vale la destinazione salvata con l'ordine; la riga dell'indirizzo serve solo se il documento non l'ha (campo nullo nella procedura).
                Dim destinazione As List(Of String) = If(inputs.FromDocument, DestinationLines(DbText(drTestata, "DestinazioneMerci")), New List(Of String)())

                Dim dsdata As New DataSet
                Dim sqlAdp As New MySqlDataAdapter(cmd)
                If destinazione.Count = 0 Then
                    sqlAdp.Fill(dsdata, "utentiindirizzi")
                Else
                    dsdata.Tables.Add("utentiindirizzi")
                    StrCarrello &= "<tr><td bgcolor=whitesmoke valign=top>Indirizzo<br/>spedizione:</td><td colspan=2 style=""vertical-align:top;"">" &
                                   String.Join("<br>", destinazione.ConvertAll(Function(line) HttpUtility.HtmlEncode(line)).ToArray()) & "</td></tr>"
                    indirizzoAlternativo = String.Join(" - ", destinazione.ToArray())
                End If

                For Each ROW As DataRow In dsdata.Tables(0).Rows
                    RagioneSocialeA = ROW("RagioneSocialeA").ToString()
                    NomeA = ROW("NomeA").ToString()
                    Indirizzo2 = ROW("IndirizzoA").ToString()
                    Citta2 = ROW("CittaA").ToString()
                    Provincia2 = ROW("ProvinciaA").ToString()
                    Cap2 = ROW("CapA").ToString()
                Next

                If dsdata.Tables(0).Rows.Count > 0 Then
                    StrCarrello &= "<tr><td bgcolor=whitesmoke valign=top>Indirizzo<br/>Alternativo:</td><td style=""vertical-align:top;"">" & RagioneSocialeA & "<br>" & Indirizzo2 & "<br>" & Citta2 & "<br>" & Cap2 & " " & Provincia2 & "</td><td style=""vertical-align:top;"">" & NomeA & "</td></tr>"
                    indirizzoAlternativo = JoinNonEmpty(" - ",
                                                        JoinNonEmpty(", ", RagioneSocialeA, NomeA),
                                                        JoinNonEmpty(", ", Indirizzo2, Citta2, Cap2, Provincia2))
                End If

                dsdata.Dispose()
                cmd.Dispose()

                StrCarrello &= "<tr><td bgcolor=whitesmoke>Stato:</td><td colspan=2>" & drTestata.Item("StatiDescrizione1") & " - " & drTestata.Item("StatiDescrizione2") & "</td></tr>" &
                               "<tr><td bgcolor=whitesmoke>Spedizione:</td><td colspan=2>" & drTestata.Item("VettoriDescrizione") & " - " & drTestata.Item("VettoriInformazioni") & " </td></tr>"

                If Descrizione_Coupon <> "" Then
                    StrCarrello &= "<tr><td bgcolor=whitesmoke>Pagamento:</td><td colspan=2>" & drTestata.Item("PagamentiTipoDescrizione") & " - PAGATO </td></tr>"
                    StrCarrello &= "</table><table cellpadding=3 cellspacing=3 border=0 bordercolor=silver width='500' style='font-family:arial;font-size:8pt;'>"
                Else
                    StrCarrello &= "<tr><td bgcolor=whitesmoke>Pagamento:</td><td colspan=2>" & drTestata.Item("PagamentiTipoDescrizione") & " - " & drTestata.Item("PagamentiTipoInformazioni") & "</td></tr>"
                    StrCarrello &= "</table><table cellpadding=3 cellspacing=3 border=0 bordercolor=silver width='500' style='font-family:arial;font-size:8pt;'>"
                End If

                Imponibile = String.Format("{0:c}", drTestata.Item("totimponibile"))
                SpeseSped = String.Format("{0:c}", drTestata.Item("costospedizione"))
                SpeseAss = String.Format("{0:c}", drTestata.Item("costoassicurazione"))
                SpesePag = String.Format("{0:c}", drTestata.Item("costopagamento"))
                Iva = String.Format("{0:c}", drTestata.Item("totiva"))
                Totale = String.Format("{0:c}", drTestata.Item("totaledocumento"))
            End If

            Dim noteText As String = If(inputs.FromDocument, DbText(drTestata, "NoteEsterne"), Convert.ToString(inputs.NoteText).Trim())
            Dim legacyNote As String = If(inputs.FromDocument,
                                          HttpUtility.HtmlEncode(noteText).Replace(vbCr, "").Replace(vbLf, "<br>"),
                                          inputs.LegacyNoteHtml)

            drTestata.Close()
            drTestata.Dispose()
            cmdTestata.Dispose()

            emailBrand = LoadOrderEmailBrandData(conn, receiptAziendaId)
            emailPhase = "persisted-validation"
            emailFailureCode = ValidateOrderEmailContext(identity.CompanyId, receiptAziendaId, recipientEmail,
                                                        If(emailBrand Is Nothing, String.Empty, emailBrand.CompanyName))
            If emailFailureCode <> String.Empty Then Throw New InvalidOperationException(emailFailureCode)
            emailPhase = "message-build"
            emailFailureCode = "ORDER_EMAIL_BUILD_FAILURE"

            If Descrizione_Coupon <> "" Then
                StrCarrello &= "<tr><td colspan=6 bgcolor=whitesmoke><b>Coupon</b></td></tr>"
                StrCarrello &= "<tr><td colspan=6>" & Descrizione_Coupon & "</td></tr>"
                Dim couponPath As String = "coupon_stampa.aspx?id=" & HttpUtility.UrlEncode(Convert.ToString(inputs.CouponId, CultureInfo.InvariantCulture)) &
                                           "&cod=" & HttpUtility.UrlEncode(Convert.ToString(inputs.CouponCode, CultureInfo.InvariantCulture))
                Dim couponUrl As String = BuildSiteUrl(couponPath, emailBrand.SiteUrl)
                If Not String.IsNullOrWhiteSpace(couponUrl) Then
                    StrCarrello &= "<tr><td colspan=6><a href=""" & HttpUtility.HtmlAttributeEncode(couponUrl) & """>Clicca qui</a> per visualizzare il Coupon Acquistato</td></tr>"
                End If
                StrCarrello &= "<tr><td colspan=6 bgcolor=whitesmoke height=1></td></tr>"
            Else
                Dim cmdRighe As New MySqlCommand
                cmdRighe.Connection = conn
                cmdRighe.CommandType = CommandType.Text
                cmdRighe.CommandText = "SELECT vr.*, " &
                                        "img.Immagine1 AS VarianteImmagine1, img.Immagine2 AS VarianteImmagine2, img.Immagine3 AS VarianteImmagine3, img.Immagine4 AS VarianteImmagine4, img.Immagine5 AS VarianteImmagine5, img.Immagine6 AS VarianteImmagine6, " &
                                        "a.Img1 AS ArticoloImg1, a.Img2 AS ArticoloImg2, a.Img3 AS ArticoloImg3, a.Img4 AS ArticoloImg4, a.Img5 AS ArticoloImg5, a.Img6 AS ArticoloImg6, vt.Descrizione AS VarianteTaglia, vc.Descrizione AS VarianteColore " &
                                        "FROM vdocumentirighe vr " &
                                        "LEFT JOIN articoli a ON vr.ArticoliId = a.id " &
                                        "LEFT JOIN articoli_tagliecolori atc ON atc.id = vr.TCId AND atc.ArticoliId = vr.ArticoliId " &
                                        "LEFT JOIN taglie vt ON vt.id = atc.TagliaId " &
                                        "LEFT JOIN colori vc ON vc.id = atc.ColoreId " &
                                        "LEFT JOIN immagini img ON img.id = atc.immaginiId " &
                                        "WHERE vr.DocumentiId=?id"
                cmdRighe.Parameters.AddWithValue("?id", id)

                Dim drRighe As MySqlDataReader = cmdRighe.ExecuteReader()
                While drRighe.Read()
                    Dim emailLine As New OrderEmailLine()
                    emailLine.Code = DbText(drRighe, "codice")
                    emailLine.Ean = DbText(drRighe, "ean")
                    emailLine.Description = DbText(drRighe, "descrizione1")
                    ' TAGLIE-COLORI-SITO-1B: taglia e colore della riga, vuoti per gli articoli senza varianti.
                    emailLine.VariantLabel = KeepStoreVariantChoice.LabelFromData(drRighe("VarianteTaglia"), drRighe("VarianteColore"))
                    Dim legacyVariantHtml As String = If(emailLine.VariantLabel = String.Empty, String.Empty, "<br/>" & HttpUtility.HtmlEncode(emailLine.VariantLabel))
                    emailLine.Quantity = FormatQuantity(drRighe.Item("qnt"))
                    emailLine.ImageUrl = ResolveOrderProductImageUrl(If(inputs.FromDocument, emailBrand.SiteUrl, ""), BuildOrderProductImageCandidates(drRighe))
                    emailLine.ImageAlt = JoinNonEmpty(" - ", emailLine.Code, emailLine.Description)
                    If IvaTipo = 1 Then
                        emailLine.UnitPrice = String.Format("{0:c}", drRighe.Item("prezzo"))
                        emailLine.LineTotal = String.Format("{0:c}", drRighe.Item("importo"))
                        StrCarrello &= "<tr><td>" & drRighe.Item("marchedescrizione") & " " & drRighe.Item("codice") & "</td><td>" & drRighe.Item("descrizione1") & legacyVariantHtml & "</td><td align=right>" & drRighe.Item("qnt") & "</td><td nowrap align=right>" & String.Format("{0:c}", drRighe.Item("prezzo")) & "</td><td nowrap align=right><b>" & String.Format("{0:c}", drRighe.Item("importo")) & "</td></tr>"
                    ElseIf IvaTipo = 2 Then
                        emailLine.UnitPrice = String.Format("{0:c}", drRighe.Item("prezzoivato"))
                        emailLine.LineTotal = String.Format("{0:c}", drRighe.Item("importoivato"))
                        StrCarrello &= "<tr><td>" & drRighe.Item("marchedescrizione") & " " & drRighe.Item("codice") & "</td><td>" & drRighe.Item("descrizione1") & legacyVariantHtml & "</td><td align=right>" & drRighe.Item("qnt") & "</td><td nowrap align=right>" & String.Format("{0:c}", drRighe.Item("prezzoivato")) & "</td><td nowrap align=right><b>" & String.Format("{0:c}", drRighe.Item("importoivato")) & "</td></tr>"
                        StrCarrello &= "<tr><td></td><td colspan=""2"" bgcolor=whitesmoke align=right style=""font-size:7pt;""><span style=""color:red;"">IVA " & drRighe.Item("ValoreIva") & "%</span> - <i>" & drRighe.Item("DescrizioneIva") & "</i></td><td nowrap align=right></td><td nowrap align=right></td></tr>"
                    End If
                    righeOrdine.Add(emailLine)
                    StrCarrello &= "<tr><td colspan=5 bgcolor=whitesmoke height=1></td></tr>"
                End While

                drRighe.Close()
                drRighe.Dispose()
                cmdRighe.Dispose()
            End If

            StrCarrello &= "<tr><td colspan=2>" & StrIva & "</td><td colspan=2 bgcolor=whitesmoke align=right>Imponibile:</td><td bgcolor=whitesmoke nowrap align=right><b>" & Imponibile & "</td></tr>" &
                           "<tr><td colspan=2></td><td colspan=2 bgcolor=whitesmoke align=right>Spedizione:</td><td bgcolor=whitesmoke nowrap align=right><b>" & SpeseSped & "</td></tr>" &
                           "<tr><td colspan=2></td><td colspan=2 bgcolor=whitesmoke align=right>Assicurazione:</td><td bgcolor=whitesmoke nowrap align=right><b>" & SpeseAss & "</td></tr>" &
                           "<tr><td colspan=2></td><td colspan=2 bgcolor=whitesmoke align=right>Pagamento:</td><td bgcolor=whitesmoke nowrap align=right><b>" & SpesePag & "</td></tr>" &
                           "<tr><td colspan=2></td><td colspan=2 bgcolor=whitesmoke align=right>Iva:</td><td bgcolor=whitesmoke nowrap align=right><b>" & Iva & "</td></tr>" &
                           "<tr><td colspan=2></td><td colspan=2 bgcolor=whitesmoke align=right><b>Totale:</td><td bgcolor=whitesmoke nowrap align=right><b>" & Totale & "</td></tr>" &
                           "</table>"

            ' ORDER-WITHDRAWAL-ONLINE-1C: informazioni sul recesso per esteso, anche se poi si usa il corpo di ripiego. Un errore qui non ferma la conferma.
            emailBrand.WithdrawalInfo = LoadWithdrawalInfo(conn, receiptAziendaId, id, documento, emailBrand)

            Dim legacySubject As String = "Conferma " & documento & " dal sito " & emailBrand.CompanyName
            Dim legacyBody As String = "<font face=arial size=2 color=black>Gentile " & recipientName & "," &
                                       "<br>La ringraziamo per aver preferito " & emailBrand.CompanyName & ", abbiamo ricevuto la sua richiesta di " & documento & ",<br>Le riportiamo di seguito l'elenco completo dei prodotti scelti e le condizioni commerciali.</font>" &
                                       StrCarrello

            If documento.Contains("Preventivo") = True Then
                legacyBody &= "<br/><span style=""font-size:9pt; color:red;"">Le ricordiamo che tale documento non ha nessuna validità di impegno poichè non è un ORDINE ma semplicemente un PREVENTIVO online.<br/>Se vuole può convertirlo in ordine contattandoci, ed indicando il tipo di pagamento che vuole effettuare.<br/>Oppure può rifare l’ordine on-line e alla fine del carrello deve cliccare sul tasto ""CONFERMA ORDINE"" e non ""SALVA PREVENTIVO"".<br/>Dopodichè seguendo le istruzioni, potrà procedere al pagamento.</span>"
            End If

            legacyBody &= "<br/><br/><font face=arial size=2 color=black><b>NOTE: </b><br>" & legacyNote & "</font>" &
                          "<br/><font face=arial size=2 color=black><b>" & emailBrand.CompanyName & "</b><br>Sito Web: <a href=" & HttpUtility.HtmlAttributeEncode(emailBrand.SiteUrl) & ">" & HttpUtility.HtmlEncode(emailBrand.SiteUrl) & "</a>" & BuildOptionalOrderSupportLink(emailBrand.SupportEmail) & "</font>"

            emailPhase = "template-render"
            emailFailureCode = "ORDER_EMAIL_TEMPLATE_FAILURE"
            Dim renderedEmail As KeepStoreEmailRenderResult = TryRenderOrderConfirmationEmail(documento,
                                                                                              numeroDocumento,
                                                                                              dataDocumento,
                                                                                              statoDocumento,
                                                                                              clienteRiepilogo,
                                                                                              recapitiRiepilogo,
                                                                                              indirizzoAlternativo,
                                                                                              pagamentoDescrizione,
                                                                                              pagamentoInformazioni,
                                                                                              spedizioneDescrizione,
                                                                                              spedizioneInformazioni,
                                                                                              Imponibile,
                                                                                              SpeseSped,
                                                                                              SpeseAss,
                                                                                              SpesePag,
                                                                                              Iva,
                                                                                              Totale,
                                                                                              StrIva,
                                                                                              dataDocumentoDisplay,
                                                                                               Descrizione_Coupon,
                                                                                               righeOrdine,
                                                                                               IvaTipo,
                                                                                               emailBrand,
                                                                                               recipientName,
                                                                                               recipientEmail,
                                                                                               id,
                                                                                               n,
                                                                                               noteText,
                                                                                               inputs.FromDocument)
            If renderedEmail Is Nothing OrElse String.IsNullOrWhiteSpace(renderedEmail.HtmlBody) Then
                KeepStoreLog.Info("ordine-email", "result=fallback phase=template-render code=ORDER_EMAIL_TEMPLATE_FAILURE", HttpContext.Current)
            End If

            Dim emailRequest As New TenantEmailDeliveryRequest() With {
                .AziendaId = receiptAziendaId,
                .CorrelationId = "order-" & id.ToString(CultureInfo.InvariantCulture) & "-" & Guid.NewGuid().ToString("N"),
                .Classification = TenantEmailMessageClassifications.OrderConfirmation,
                .Subject = legacySubject,
                .HtmlBody = legacyBody & WithdrawalFallbackHtml(emailBrand.WithdrawalInfo),
                .PlainTextBody = "Conferma " & documento & " n. " & numeroDocumento & WithdrawalFallbackText(emailBrand.WithdrawalInfo)
            }
            emailRequest.ToRecipients.Add(New TenantEmailRecipient() With {.Address = recipientEmail, .DisplayName = recipientName})

            If renderedEmail IsNot Nothing AndAlso Not String.IsNullOrWhiteSpace(renderedEmail.HtmlBody) Then
                emailRequest.Subject = BuildOrderConfirmationSubject(documento, numeroDocumento, dataDocumentoDisplay, pagamentoDescrizione, pagamentoInformazioni, emailBrand.CompanyName)
                emailRequest.HtmlBody = renderedEmail.HtmlBody
                emailRequest.PlainTextBody = renderedEmail.PlainTextBody
            End If

            Return emailRequest
        Finally
            If connDestAlt.State = ConnectionState.Open Then
                connDestAlt.Close()
                connDestAlt.Dispose()
            End If
        End Try
    End Function

    ' Vuoto se la funzione e spenta, se il documento non e un ordine del sito o se la lettura non riesce.
    Private Shared Function LoadWithdrawalInfo(ByVal conn As MySqlConnection, ByVal aziendaId As Integer, ByVal documentId As Integer,
                                               ByVal documento As String, ByVal brand As OrderEmailBrandData) As List(Of WithdrawalSection)
        Try
            If documento.Contains("Preventivo") Then Return New List(Of WithdrawalSection)()
            Dim pageUrl As String = BuildSiteUrl("recesso.aspx?ordine=" & documentId.ToString(CultureInfo.InvariantCulture), brand.SiteUrl)
            Return KeepStoreWithdrawalText.Sections(KeepStoreWithdrawalText.ReadSettings(conn, aziendaId, documentId), brand.CompanyName, brand.WithdrawalAddress, brand.SupportEmail, pageUrl)
        Catch
            KeepStoreLog.Info("ordine-email", "result=withdrawal-info-missing phase=message-build", HttpContext.Current)
            Return New List(Of WithdrawalSection)()
        End Try
    End Function

    Public Shared Function WithdrawalFallbackHtml(ByVal sections As List(Of WithdrawalSection)) As String
        If sections Is Nothing OrElse sections.Count = 0 Then Return String.Empty
        Return "<div style=""font-family:arial;font-size:10pt;color:black;""><h2>Diritto di recesso</h2>" & KeepStoreWithdrawalText.Html(sections, "") & "</div>"
    End Function

    Public Shared Function WithdrawalFallbackText(ByVal sections As List(Of WithdrawalSection)) As String
        If sections Is Nothing OrElse sections.Count = 0 Then Return String.Empty
        Return vbCrLf & vbCrLf & "Diritto di recesso" & vbCrLf & KeepStoreWithdrawalText.PlainText(sections)
    End Function

    Public Shared Function ValidateOrderEmailContext(ByVal tenantCompanyId As Integer,
                                                      ByVal persistedCompanyId As Integer,
                                                      ByVal recipientEmail As String,
                                                      ByVal companyName As String) As String
        If persistedCompanyId <= 0 OrElse persistedCompanyId <> tenantCompanyId Then Return "ORDER_EMAIL_PERSISTED_TENANT_MISMATCH"
        If String.IsNullOrWhiteSpace(recipientEmail) Then Return "ORDER_EMAIL_RECIPIENT_MISSING"
        If String.IsNullOrWhiteSpace(companyName) Then Return "ORDER_EMAIL_COMPANY_BRAND_MISSING"
        Return String.Empty
    End Function

    Public Shared Function BuildOptionalOrderSupportLink(ByVal supportEmail As String) As String
        If String.IsNullOrWhiteSpace(supportEmail) Then Return String.Empty
        Return " - Email: <a href=""mailto:" & HttpUtility.HtmlAttributeEncode(supportEmail) & """>" & HttpUtility.HtmlEncode(supportEmail) & "</a>"
    End Function

    ' Testo salvato in documenti.DestinazioneMerci: righe non vuote, senza le etichette rimaste senza numero.
    Public Shared Function DestinationLines(ByVal value As String) As List(Of String)
        Dim lines As New List(Of String)()
        For Each part As String In Convert.ToString(value).Split(New Char() {ControlChars.Cr, ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
            Dim line As String = part.Trim()
            If line.Length > 0 AndAlso line <> "Tel." AndAlso line <> "Fax." Then lines.Add(line)
        Next
        Return lines
    End Function

    Public Shared Function TryRenderOrderConfirmationEmail(ByVal documento As String,
                                                     ByVal numeroDocumento As String,
                                                     ByVal dataDocumento As String,
                                                     ByVal statoDocumento As String,
                                                     ByVal clienteRiepilogo As String,
                                                     ByVal recapitiRiepilogo As String,
                                                     ByVal indirizzoAlternativo As String,
                                                     ByVal pagamentoDescrizione As String,
                                                     ByVal pagamentoInformazioni As String,
                                                     ByVal spedizioneDescrizione As String,
                                                     ByVal spedizioneInformazioni As String,
                                                     ByVal imponibile As String,
                                                     ByVal speseSpedizione As String,
                                                     ByVal speseAssicurazione As String,
                                                     ByVal spesePagamento As String,
                                                     ByVal iva As String,
                                                     ByVal totale As String,
                                                     ByVal notaIva As String,
                                                     ByVal dataDocumentoDisplay As String,
                                                     ByVal descrizioneCoupon As String,
                                                     ByVal righeOrdine As List(Of OrderEmailLine),
                                                      ByVal ivaTipo As Integer,
                                                      ByVal emailBrand As OrderEmailBrandData,
                                                      ByVal recipientName As String,
                                                      ByVal recipientEmail As String,
                                                      ByVal idDocumento As Integer,
                                                      ByVal numeroDocumentoNumerico As Long,
                                                     ByVal noteDocumento As String,
                                                     ByVal pagamentoConfermato As Boolean) As KeepStoreEmailRenderResult
        Try
            Dim companyName As String = If(emailBrand Is Nothing, "", emailBrand.CompanyName)
            Dim model As New KeepStoreEmailMessageModel()

            ApplyOrderEmailBrand(model.Brand, emailBrand, companyName)
            model.Recipient.DisplayName = recipientName
            model.Recipient.Email = recipientEmail

            model.Title = BuildOrderEmailTitle(documento, numeroDocumento, dataDocumentoDisplay, pagamentoDescrizione, pagamentoInformazioni)
            model.StatusBadge = If(IsBankTransferPayment(pagamentoDescrizione, pagamentoInformazioni), "In attesa di bonifico", "Ordine ricevuto")
            model.Preheader = JoinNonEmpty(" - ", "Riepilogo " & documento & " n. " & numeroDocumento, dataDocumentoDisplay)
            model.Intro = "Gentile " & recipientName & ", abbiamo ricevuto la sua richiesta di " & documento & ". Di seguito trova il riepilogo dell'ordine e delle condizioni commerciali."
            AddHighlightItem(model, documento, "n. " & numeroDocumento)
            AddHighlightItem(model, "Data", dataDocumentoDisplay)
            AddHighlightItem(model, "Totale", totale)
            AddHighlightItem(model, "Pagamento", pagamentoDescrizione)
            AddHighlightItem(model, "Spedizione", CleanField(spedizioneDescrizione))
            model.BodyLines.Add("Abbiamo ricevuto il tuo ordine. Riceverai aggiornamenti quando l'ordine sara lavorato o spedito.")
            model.ActionIntro = "Dalla tua area cliente puoi verificare i dettagli dell’ordine, consultare le fatture di cortesia e controllare in tempo reale lo stato della spedizione."
            model.LegalTitle = "Informazioni sul documento di vendita"
            model.LegalText = "Per l'emissione del documento di vendita, faranno fede le informazioni fornite dall'utente al momento della trasmissione dell'ordine tramite il Sito, che l'utente dichiara con la formulazione dell’ordine di acquisto, essere rispondenti al vero. Nessuna variazione sarà possibile, dopo l'emissione del documento di vendita. L'utente si impegna a tenere il venditore indenne e manlevato da qualunque danno allo stesso possa derivare, comprese eventuali sanzioni, nel caso in cui i dati forniti dall'utente tramite il Sito per l'emissione del documento di vendita non siano rispondenti al vero."

            If documento.Contains("Preventivo") Then
                model.BodyLines.Add("Questo documento e un preventivo online e non costituisce impegno d'ordine.")
            End If

            If emailBrand IsNot Nothing AndAlso emailBrand.WithdrawalInfo IsNot Nothing AndAlso emailBrand.WithdrawalInfo.Count > 0 Then
                model.TermsTitle = "Diritto di recesso"
                model.TermsHtml = KeepStoreWithdrawalText.Html(emailBrand.WithdrawalInfo, "")
                model.TermsPlainText = KeepStoreWithdrawalText.PlainText(emailBrand.WithdrawalInfo)
                Dim withdrawalUrl As String = BuildSiteUrl("recesso.aspx?ordine=" & idDocumento.ToString(CultureInfo.InvariantCulture), emailBrand.SiteUrl)
                If Not String.IsNullOrWhiteSpace(withdrawalUrl) Then model.BodyLines.Add("Le informazioni sul diritto di recesso sono in fondo a questa e-mail. Per recedere dal contratto apri questa pagina: " & withdrawalUrl)
            End If

            If Not String.IsNullOrWhiteSpace(descrizioneCoupon) Then
                model.BodyLines.Add("Il documento contiene un coupon acquistato. Il link coupon resta gestito dal flusso esistente.")
            End If

            Dim summaryBlock As New KeepStoreEmailInfoBlock()
            summaryBlock.Title = "Riepilogo ordine"
            AddInfoItem(summaryBlock, "Ordine n.", numeroDocumento)
            AddInfoItem(summaryBlock, "Data ordine", dataDocumentoDisplay)
            AddInfoItem(summaryBlock, "Stato", statoDocumento)
            AddInfoItem(summaryBlock, "Totale", totale)
            AddInfoItem(summaryBlock, "Pagamento", CleanField(pagamentoDescrizione))
            AddInfoItem(summaryBlock, "Spedizione", CleanField(spedizioneDescrizione))
            AddInfoItem(summaryBlock, "Cliente", clienteRiepilogo)
            If Not String.IsNullOrWhiteSpace(indirizzoAlternativo) Then
                AddInfoItem(summaryBlock, "Indirizzo spedizione", indirizzoAlternativo)
            End If
            model.InfoBlocks.Add(summaryBlock)

            Dim paymentBlock As New KeepStoreEmailInfoBlock()
            paymentBlock.Title = "Pagamento"
            AddInfoItem(paymentBlock, "Metodo", pagamentoDescrizione)
            Dim paymentInfo As New KeepStoreEmailPaymentInfo()
            paymentInfo.Description = pagamentoDescrizione
            paymentInfo.Information = pagamentoInformazioni
            paymentInfo.OrderNumber = numeroDocumento
            paymentInfo.Beneficiary = model.Brand.Beneficiary
            paymentInfo.Iban = model.Brand.Iban
            paymentInfo.SwiftCode = model.Brand.SwiftCode
            paymentInfo.BankName = model.Brand.BankName
            paymentInfo.AmountDue = totale
            paymentInfo.RecommendedCause = BuildBankTransferCause(numeroDocumento, dataDocumentoDisplay)
            paymentInfo.IsBankTransfer = IsBankTransferPayment(pagamentoDescrizione, pagamentoInformazioni)
            paymentInfo.IsCashOnDelivery = IsCashOnDeliveryPayment(pagamentoDescrizione, pagamentoInformazioni)
            paymentInfo.IsOnline = IsOnlinePayment(pagamentoDescrizione, pagamentoInformazioni)
            paymentInfo.IsGatewayConfirmed = pagamentoConfermato OrElse Not String.IsNullOrWhiteSpace(descrizioneCoupon)
            For Each line As String In KeepStoreEmailPaymentMicrocopy.BuildPaymentCopy(paymentInfo)
                AddInfoItem(paymentBlock, "", line)
            Next
            model.InfoBlocks.Add(paymentBlock)

            Dim shippingBlock As New KeepStoreEmailInfoBlock()
            shippingBlock.Title = "Spedizione"
            Dim shippingInfo As New KeepStoreEmailShippingInfo()
            shippingInfo.CarrierName = CleanField(spedizioneDescrizione)
            shippingInfo.MethodDescription = CleanDistinctField(spedizioneInformazioni, spedizioneDescrizione)
            For Each line As String In KeepStoreEmailShippingMicrocopy.BuildShippingCopy(shippingInfo)
                AddInfoItem(shippingBlock, "", line)
            Next
            model.InfoBlocks.Add(shippingBlock)

            If righeOrdine IsNot Nothing AndAlso righeOrdine.Count > 0 Then
                For Each line As OrderEmailLine In righeOrdine
                    Dim product As New KeepStoreEmailProductLine()
                    product.Code = line.Code
                    product.Ean = line.Ean
                    product.Description = line.Description
                    product.VariantLabel = line.VariantLabel
                    product.Quantity = line.Quantity
                    product.UnitPrice = line.UnitPrice
                    product.LineTotal = line.LineTotal
                    product.ImageUrl = line.ImageUrl
                    product.ImageAlt = line.ImageAlt
                    model.ProductLines.Add(product)
                Next
                model.ProductTableCaption = BuildProductVatCaption(ivaTipo)
            End If

            Dim totalsBlock As New KeepStoreEmailInfoBlock()
            totalsBlock.Title = "Importi"
            AddInfoItem(totalsBlock, "Imponibile", imponibile)
            AddInfoItem(totalsBlock, "Spedizione", speseSpedizione)
            AddInfoItem(totalsBlock, "Assicurazione", speseAssicurazione)
            AddInfoItem(totalsBlock, "Pagamento", spesePagamento)
            AddInfoItem(totalsBlock, "IVA", iva)
            AddInfoItem(totalsBlock, "Totale", totale)
            model.InfoBlocks.Add(totalsBlock)

            Dim nextStepsBlock As New KeepStoreEmailInfoBlock()
            nextStepsBlock.Title = "Prossimi passi"
            If IsBankTransferPayment(pagamentoDescrizione, pagamentoInformazioni) Then
                AddInfoItem(nextStepsBlock, "1", "Effettuare il bonifico usando la causale indicata.")
                AddInfoItem(nextStepsBlock, "2", "Verificheremo il pagamento dopo l'accredito.")
                AddInfoItem(nextStepsBlock, "3", "Prepareremo l'ordine secondo disponibilita e condizioni concordate.")
                AddInfoItem(nextStepsBlock, "4", "La spedizione seguira il metodo selezionato.")
            Else
                AddInfoItem(nextStepsBlock, "1", "Abbiamo registrato la richiesta.")
                AddInfoItem(nextStepsBlock, "2", "Verificheremo pagamento e disponibilita secondo il metodo scelto.")
                AddInfoItem(nextStepsBlock, "3", "Ricevera aggiornamenti dai canali previsti dal sito.")
            End If
            model.InfoBlocks.Add(nextStepsBlock)

            Dim supportBlock As New KeepStoreEmailInfoBlock()
            supportBlock.Title = "Assistenza ordine"
            AddInfoItem(supportBlock, "Riferimento", JoinNonEmpty(" ", "Ordine n.", numeroDocumento))
            AddInfoItem(supportBlock, "Email", model.Brand.SupportEmail)
            AddInfoItem(supportBlock, "Telefono", model.Brand.Phone)
            model.InfoBlocks.Add(supportBlock)

            If Not String.IsNullOrWhiteSpace(noteDocumento) Then
                Dim noteBlock As New KeepStoreEmailInfoBlock()
                noteBlock.Title = "Note"
                noteBlock.Body = noteDocumento
                model.InfoBlocks.Add(noteBlock)
            End If

            Dim detailPath As String = "/documentidettaglio.aspx?id=" & idDocumento.ToString(CultureInfo.InvariantCulture) & "&ndoc=" & numeroDocumentoNumerico.ToString(CultureInfo.InvariantCulture)
            Dim detailUrl As String = BuildSiteUrl("login.aspx?ReturnUrl=" & HttpUtility.UrlEncode(detailPath), model.Brand.SiteUrl)
            If Not String.IsNullOrWhiteSpace(detailUrl) Then
                Dim action As New KeepStoreEmailActionLink()
                action.Text = "Visualizza ordine"
                action.Url = detailUrl
                model.ActionLink = action

                Dim accountAction As New KeepStoreEmailActionLink()
                accountAction.Text = "Accedi al tuo account"
                accountAction.Url = BuildSiteUrl("login.aspx", model.Brand.SiteUrl)
                model.SecondaryActionLink = accountAction
            End If

            model.FooterNote = "Questa email e stata generata automaticamente in seguito alla richiesta d'ordine."

            Return KeepStoreEmailRenderer.Render(model)
        Catch
            Return Nothing
        End Try
    End Function

    Public Shared Function BuildOrderConfirmationSubject(ByVal documento As String,
                                                   ByVal numeroDocumento As String,
                                                   ByVal dataDocumentoDisplay As String,
                                                   ByVal pagamentoDescrizione As String,
                                                   ByVal pagamentoInformazioni As String,
                                                   ByVal companyName As String) As String
        If documento.Contains("Preventivo") Then
            Return KeepStoreEmailSubjects.QuoteConfirmation(companyName, numeroDocumento, dataDocumentoDisplay)
        End If

        If IsBankTransferPayment(pagamentoDescrizione, pagamentoInformazioni) Then
            Return KeepStoreEmailSubjects.OrderBankTransfer(companyName, numeroDocumento, dataDocumentoDisplay)
        End If

        Return KeepStoreEmailSubjects.OrderConfirmation(companyName, numeroDocumento, dataDocumentoDisplay)
    End Function

    Public Shared Function BuildOrderEmailTitle(ByVal documento As String,
                                          ByVal numeroDocumento As String,
                                          ByVal dataDocumentoDisplay As String,
                                          ByVal pagamentoDescrizione As String,
                                          ByVal pagamentoInformazioni As String) As String
        If IsBankTransferPayment(pagamentoDescrizione, pagamentoInformazioni) Then
            Return JoinNonEmpty(" ", "Ordine n.", numeroDocumento, If(String.IsNullOrWhiteSpace(dataDocumentoDisplay), "", "del " & dataDocumentoDisplay), "in attesa di bonifico")
        End If

        Return JoinNonEmpty(" ", "Conferma " & documento & " n.", numeroDocumento, If(String.IsNullOrWhiteSpace(dataDocumentoDisplay), "", "del " & dataDocumentoDisplay))
    End Function

    Public Shared Sub AddHighlightItem(ByVal model As KeepStoreEmailMessageModel, ByVal label As String, ByVal value As String)
        If model Is Nothing OrElse model.HighlightItems Is Nothing OrElse String.IsNullOrWhiteSpace(value) Then
            Return
        End If

        Dim item As New KeepStoreEmailInfoItem()
        item.Label = If(label, "")
        item.Value = value
        model.HighlightItems.Add(item)
    End Sub

    Public Shared Sub AddInfoItem(ByVal block As KeepStoreEmailInfoBlock, ByVal label As String, ByVal value As String)
        If block Is Nothing OrElse String.IsNullOrWhiteSpace(value) Then
            Return
        End If

        Dim item As New KeepStoreEmailInfoItem()
        item.Label = If(label, "")
        item.Value = value
        block.Items.Add(item)
    End Sub

    Public Shared Function LoadOrderEmailBrandData(ByVal conn As MySqlConnection,
                                             Optional ByVal persistedAziendaId As Integer = 0) As OrderEmailBrandData
        Dim data As New OrderEmailBrandData()
        data.SiteUrl = BuildSiteHomeUrl()

        If conn Is Nothing OrElse conn.State <> ConnectionState.Open Then
            Return data
        End If

        Dim aziendaId As Integer = persistedAziendaId
        If aziendaId <= 0 Then
            Return data
        End If

        Try
            Using cmd As New MySqlCommand("SELECT RagioneSociale, Indirizzo, Cap, Citta, Provincia, Telefono, email, URL1, URL2, Piva, CodiceFiscale, email_pec, codice_sdi, Iban, SwiftCode, NomeBanca, LogoWeb FROM aziende WHERE id=?id LIMIT 1", conn)
                cmd.Parameters.AddWithValue("?id", aziendaId)
                Using reader As MySqlDataReader = cmd.ExecuteReader()
                    If reader.Read() Then
                        data.CompanyName = FirstNonEmpty(DbText(reader, "RagioneSociale"), data.CompanyName)
                        data.SupportEmail = FirstNonEmpty(DbText(reader, "email"), data.SupportEmail)
                        data.Phone = DbText(reader, "Telefono")
                        data.SiteUrl = BuildCompanySiteUrl(DbText(reader, "URL1"), DbText(reader, "URL2"), data.SiteUrl)
                        data.LogoWeb = FirstNonEmpty(DbText(reader, "LogoWeb"), data.LogoWeb)
                        data.Iban = DbText(reader, "Iban")
                        data.SwiftCode = DbText(reader, "SwiftCode")
                        data.BankName = DbText(reader, "NomeBanca")
                        data.Beneficiary = data.CompanyName
                        data.AddressLine = DbText(reader, "Indirizzo")
                        data.CityLine = JoinNonEmpty(" ", DbText(reader, "Cap"), DbText(reader, "Citta"), DbText(reader, "Provincia"))
                        data.WithdrawalAddress = KeepStoreWithdrawalText.AddressLines(DbText(reader, "Indirizzo"), DbText(reader, "Cap"), DbText(reader, "Citta"), DbText(reader, "Provincia"))
                        data.VatNumber = DbText(reader, "Piva")
                        data.FiscalCode = DbText(reader, "CodiceFiscale")
                        data.Pec = DbText(reader, "email_pec")
                        data.Sdi = DbText(reader, "codice_sdi")
                        data.AdministrativeRecipient = data.SupportEmail
                    End If
                End Using
            End Using
        Catch
        End Try

        Return data
    End Function

    Public Shared Sub ApplyOrderEmailBrand(ByVal brand As KeepStoreEmailBrandInfo, ByVal data As OrderEmailBrandData, ByVal fallbackCompanyName As String)
        If brand Is Nothing Then
            Return
        End If

        If data Is Nothing Then
            data = New OrderEmailBrandData()
        End If

        brand.CompanyName = FirstNonEmpty(data.CompanyName, fallbackCompanyName)
        brand.SupportEmail = data.SupportEmail
        brand.Phone = data.Phone
        brand.SiteUrl = FirstNonEmpty(data.SiteUrl, BuildSiteHomeUrl())
        brand.LogoWeb = data.LogoWeb
        brand.Iban = data.Iban
        brand.SwiftCode = data.SwiftCode
        brand.BankName = data.BankName
        brand.Beneficiary = FirstNonEmpty(data.Beneficiary, brand.CompanyName)
        brand.AddressLine = data.AddressLine
        brand.CityLine = data.CityLine
        brand.VatNumber = data.VatNumber
        brand.FiscalCode = If(String.Equals(data.FiscalCode, data.VatNumber, StringComparison.OrdinalIgnoreCase), "", data.FiscalCode)
        brand.Pec = data.Pec
        brand.Sdi = data.Sdi
    End Sub

    Public Shared Function BuildBankTransferCause(ByVal numeroDocumento As String, ByVal dataDocumentoDisplay As String) As String
        If String.IsNullOrWhiteSpace(numeroDocumento) Then
            Return ""
        End If

        Dim cause As String = "Pagamento ordine n. " & numeroDocumento.Trim()
        Dim dateOnly As String = ExtractDateOnly(dataDocumentoDisplay)
        If Not String.IsNullOrWhiteSpace(dateOnly) Then
            cause &= " del " & dateOnly
        End If
        Return cause
    End Function

    Public Shared Function ExtractDateOnly(ByVal value As String) As String
        If String.IsNullOrWhiteSpace(value) Then
            Return ""
        End If

        Dim parsed As DateTime
        If DateTime.TryParse(value, CultureInfo.GetCultureInfo("it-IT"), DateTimeStyles.None, parsed) OrElse
           DateTime.TryParse(value, CultureInfo.CurrentCulture, DateTimeStyles.None, parsed) Then
            If parsed = DateTime.MinValue Then Return ""
            Return parsed.ToString("dd/MM/yyyy", CultureInfo.GetCultureInfo("it-IT"))
        End If

        Dim trimmed As String = value.Trim()
        If trimmed.Length >= 10 Then
            Return trimmed.Substring(0, 10)
        End If
        Return trimmed
    End Function

    Public Shared Function BuildProductVatCaption(ByVal ivaTipo As Integer) As String
        If ivaTipo = 2 Then
            Return "Prezzi prodotti IVA inclusa"
        End If
        Return "Prezzi prodotti IVA esclusa"
    End Function

    Public Shared Function BuildOrderProductImageCandidates(ByVal row As MySqlDataReader) As String()
        Dim candidates As New List(Of String)()
        AddImageCandidate(candidates, DbText(row, "Img1"))
        AddImageCandidate(candidates, DbText(row, "VarianteImmagine1"))
        AddImageCandidate(candidates, DbText(row, "VarianteImmagine2"))
        AddImageCandidate(candidates, DbText(row, "VarianteImmagine3"))
        AddImageCandidate(candidates, DbText(row, "VarianteImmagine4"))
        AddImageCandidate(candidates, DbText(row, "VarianteImmagine5"))
        AddImageCandidate(candidates, DbText(row, "VarianteImmagine6"))
        AddImageCandidate(candidates, DbText(row, "ArticoloImg1"))
        AddImageCandidate(candidates, DbText(row, "ArticoloImg2"))
        AddImageCandidate(candidates, DbText(row, "ArticoloImg3"))
        AddImageCandidate(candidates, DbText(row, "ArticoloImg4"))
        AddImageCandidate(candidates, DbText(row, "ArticoloImg5"))
        AddImageCandidate(candidates, DbText(row, "ArticoloImg6"))
        Return candidates.ToArray()
    End Function

    Public Shared Sub AddImageCandidate(ByVal candidates As List(Of String), ByVal value As String)
        If candidates Is Nothing OrElse String.IsNullOrWhiteSpace(value) Then
            Return
        End If

        Dim cleaned As String = value.Trim()
        For Each existing As String In candidates
            If String.Equals(existing, cleaned, StringComparison.OrdinalIgnoreCase) Then
                Return
            End If
        Next
        candidates.Add(cleaned)
    End Sub

    Public Shared Function ResolveOrderProductImageUrl(ByVal siteUrl As String, ParamArray rawFileNames() As String) As String
        If rawFileNames Is Nothing OrElse rawFileNames.Length = 0 Then
            Return ""
        End If

        For Each rawFileName As String In rawFileNames
            Dim resolved As String = ThemeManager.ProductThumbnailImageUrl(rawFileName)
            If String.Equals(resolved, ThemeManager.PlaceholderProductImageUrl(), StringComparison.OrdinalIgnoreCase) Then Continue For
            If resolved.StartsWith("http://", StringComparison.OrdinalIgnoreCase) OrElse resolved.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then Return resolved
            Return BuildSiteUrl(resolved, siteUrl)
        Next

        Return ""
    End Function

    Public Shared Function FormatQuantity(ByVal value As Object) As String
        If value Is Nothing OrElse Convert.IsDBNull(value) Then Return ""

        ' MISSING-PARAM-PAGES-1A: un numero non passa dal testo; con la virgola italiana 1,5 riletto come invariante diventava 15.
        Dim culture As CultureInfo = CultureInfo.GetCultureInfo("it-IT")
        If TypeOf value Is Decimal OrElse TypeOf value Is Double OrElse TypeOf value Is Single OrElse
           TypeOf value Is Integer OrElse TypeOf value Is Long Then
            Return Convert.ToDecimal(value, CultureInfo.InvariantCulture).ToString("0.#####", culture)
        End If

        Dim text As String = Convert.ToString(value).Trim()
        Dim parsed As Decimal
        If Decimal.TryParse(text, NumberStyles.Any, CultureInfo.InvariantCulture, parsed) OrElse
           Decimal.TryParse(text, NumberStyles.Any, CultureInfo.CurrentCulture, parsed) Then
            Return parsed.ToString("0.#####", culture)
        End If

        Return text
    End Function

    Public Shared Function CleanJoinedShipping(ByVal carrier As String, ByVal service As String) As String
        Return JoinNonEmpty(" - ", CleanField(carrier), CleanDistinctField(service, carrier))
    End Function

    Public Shared Function CleanDistinctField(ByVal value As String, ByVal other As String) As String
        Dim cleaned As String = CleanField(value)
        Dim compareWith As String = CleanField(other)
        If cleaned = "" OrElse compareWith = "" Then
            Return cleaned
        End If

        If String.Equals(cleaned, compareWith, StringComparison.OrdinalIgnoreCase) Then
            Return ""
        End If
        If compareWith.IndexOf(cleaned, StringComparison.OrdinalIgnoreCase) >= 0 Then
            Return ""
        End If
        If cleaned.IndexOf(compareWith, StringComparison.OrdinalIgnoreCase) >= 0 Then
            Return cleaned
        End If
        Return cleaned
    End Function

    Public Shared Function CleanField(ByVal value As String) As String
        If String.IsNullOrWhiteSpace(value) Then
            Return ""
        End If
        Return value.Replace(ControlChars.Cr, " ").Replace(ControlChars.Lf, " ").Trim()
    End Function

    Public Shared Function BuildCompanySiteUrl(ByVal url1 As String, ByVal url2 As String, ByVal fallbackUrl As String) As String
        Dim selected As String = FirstNonEmpty(url1, url2, fallbackUrl)
        If String.IsNullOrWhiteSpace(selected) Then
            Return BuildSiteHomeUrl()
        End If
        If selected.StartsWith("//", StringComparison.Ordinal) OrElse selected.StartsWith("data:", StringComparison.OrdinalIgnoreCase) OrElse selected.StartsWith("javascript:", StringComparison.OrdinalIgnoreCase) Then
            Return BuildSiteHomeUrl()
        End If
        Return selected.Trim()
    End Function

    Public Shared Function FirstNonEmpty(ParamArray values() As String) As String
        If values Is Nothing Then
            Return ""
        End If
        For Each value As String In values
            If Not String.IsNullOrWhiteSpace(value) Then
                Return value.Trim()
            End If
        Next
        Return ""
    End Function

    Public Shared Function DbText(ByVal record As IDataRecord, ByVal fieldName As String) As String
        Try
            Dim value As Object = record.Item(fieldName)
            If value Is Nothing OrElse Convert.IsDBNull(value) Then
                Return ""
            End If

            Return Convert.ToString(value).Trim()
        Catch
            Return ""
        End Try
    End Function

    Public Shared Function JoinNonEmpty(ByVal separator As String, ParamArray values() As String) As String
        Dim parts As New List(Of String)()
        If values IsNot Nothing Then
            For Each value As String In values
                If Not String.IsNullOrWhiteSpace(value) Then
                    Dim cleaned As String = value.Trim()
                    If Not cleaned.EndsWith(":") Then
                        parts.Add(cleaned)
                    End If
                End If
            Next
        End If

        Return String.Join(separator, parts.ToArray())
    End Function

    Public Shared Function BuildSiteHomeUrl() As String
        Return BuildSiteUrl("")
    End Function

    Public Shared Function BuildSiteUrl(ByVal relativePath As String,
                                  Optional ByVal persistedSiteUrl As String = "") As String
        Dim host As String = Convert.ToString(persistedSiteUrl).Trim()
        If String.IsNullOrWhiteSpace(host) Then
            host = StorefrontSeoTenantContext.BuildCanonicalUrl(HttpContext.Current, "")
        End If
        If String.IsNullOrWhiteSpace(host) OrElse host.StartsWith("//", StringComparison.Ordinal) OrElse
           host.StartsWith("data:", StringComparison.OrdinalIgnoreCase) OrElse
           host.StartsWith("javascript:", StringComparison.OrdinalIgnoreCase) Then Return ""

        If Not host.StartsWith("http://", StringComparison.OrdinalIgnoreCase) AndAlso
           Not host.StartsWith("https://", StringComparison.OrdinalIgnoreCase) Then host = "https://" & host

        Dim parsed As Uri = Nothing
        If Not Uri.TryCreate(host, UriKind.Absolute, parsed) OrElse
           (Not String.Equals(parsed.Scheme, Uri.UriSchemeHttp, StringComparison.OrdinalIgnoreCase) AndAlso
            Not String.Equals(parsed.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase)) Then Return ""
        Return host.TrimEnd("/"c) & "/" & Convert.ToString(relativePath).TrimStart("/"c)
    End Function

    Public Shared Function FormatDocumentDate(ByVal value As String) As String
        If String.IsNullOrWhiteSpace(value) Then
            Return ""
        End If

        ' KS-QA-BROWSER-1A: le date arrivano come testo senza ambiguita (KeepStoreDates.IsoText). Prima il testo del connettore (mese/giorno) era letto
        ' come giorno/mese: la conferma mostrava 11/18/2026 00:00:00 e, con giorno fino a 12, avrebbe scambiato giorno e mese.
        Dim exact As DateTime
        If DateTime.TryParseExact(value.Trim(), New String() {"yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"}, CultureInfo.InvariantCulture, DateTimeStyles.None, exact) Then
            If exact = DateTime.MinValue Then Return ""
            Return exact.ToString(If(exact.TimeOfDay = TimeSpan.Zero, "dd/MM/yyyy", "dd/MM/yyyy HH:mm"), CultureInfo.InvariantCulture)
        End If

        Dim parsed As DateTime
        If DateTime.TryParse(value, CultureInfo.GetCultureInfo("it-IT"), DateTimeStyles.None, parsed) OrElse
           DateTime.TryParse(value, CultureInfo.CurrentCulture, DateTimeStyles.None, parsed) Then
            If parsed = DateTime.MinValue Then
                Return ""
            End If

            If parsed.TimeOfDay = TimeSpan.Zero Then
                Return parsed.ToString("dd/MM/yyyy", CultureInfo.GetCultureInfo("it-IT"))
            End If

            Return parsed.ToString("dd/MM/yyyy HH:mm", CultureInfo.GetCultureInfo("it-IT"))
        End If

        Return value.Trim()
    End Function

    Public Shared Function IsBankTransferPayment(ByVal description As String, ByVal information As String) As Boolean
        Dim value As String = (If(description, "") & " " & If(information, "")).ToLowerInvariant()
        Return value.Contains("bonifico")
    End Function

    Public Shared Function IsCashOnDeliveryPayment(ByVal description As String, ByVal information As String) As Boolean
        Dim value As String = (If(description, "") & " " & If(information, "")).ToLowerInvariant()
        Return value.Contains("contrassegno") OrElse value.Contains("contanti")
    End Function

    Public Shared Function IsOnlinePayment(ByVal description As String, ByVal information As String) As Boolean
        Dim value As String = (If(description, "") & " " & If(information, "")).ToLowerInvariant()
        Return value.Contains("paypal") OrElse value.Contains("carta") OrElse value.Contains("banca sella") OrElse value.Contains("online")
    End Function
End Class
