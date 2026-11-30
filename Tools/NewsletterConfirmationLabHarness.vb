Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Text.RegularExpressions
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-NewsletterConfirmation.ps1 (NEWSLETTER-DOUBLE-OPTIN-1A), parte LAB: esegue il servizio REALE NewsletterConfirmationService
' con il connettore del sito sul database LAB (routine dagli script del documento, applicate dalla prova) e un invio FINTO in memoria al posto della posta:
' cosi si legge il link vero dal corpo dell'e-mail. Stampa TOKEN_A per la parte HTTP della prova (codice sintetico del LAB). Verifica l'identita del LAB
' prima di tutto; utente e segreto arrivano dall'ambiente del processo. Indirizzi sintetici @example.test.

' Registro finto: raccoglie le righe per controllare che non contengano indirizzi o codici.
Public Module KeepStoreLog
    Public ReadOnly Lines As New List(Of String)()
    Public Sub Info(ByVal area As String, ByVal msg As String, Optional ByVal ctx As System.Web.HttpContext = Nothing)
        Lines.Add(area & " | " & msg)
    End Sub
    Public Sub [Error](ByVal area As String, ByVal msg As String, ByVal ex As Exception, Optional ByVal ctx As System.Web.HttpContext = Nothing)
        Lines.Add(area & " | ERROR | " & msg)
    End Sub
End Module

Public NotInheritable Class FakeDelivery
    Implements ITenantEmailDeliveryService
    Public ReadOnly Requests As New List(Of TenantEmailDeliveryRequest)()
    Private ReadOnly _succeed As Boolean
    Public Sub New(ByVal succeed As Boolean)
        _succeed = succeed
    End Sub
    Public Function Deliver(ByVal request As TenantEmailDeliveryRequest) As EmailDeliveryResult Implements ITenantEmailDeliveryService.Deliver
        Requests.Add(request)
        Dim r As New EmailDeliveryResult()
        r.Status = If(_succeed, EmailTransportOperationStatus.Succeeded, EmailTransportOperationStatus.Failed)
        r.Code = If(_succeed, "FAKE_OK", "FAKE_SMTP_DOWN")
        Return r
    End Function
End Class

Module NewsletterConfirmationLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private failed As Integer = 0
    Private total As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        total += 1
        If Not ok Then
            failed += 1
            Console.WriteLine("FAIL " & name)
        Else
            Console.WriteLine("OK " & name)
        End If
    End Sub

    Private Function Scalar(ByVal conn As MySqlConnection, ByVal sql As String) As String
        Using cmd As New MySqlCommand(sql, conn)
            Return Convert.ToString(cmd.ExecuteScalar())
        End Using
    End Function

    Private Function RowState(ByVal conn As MySqlConnection, ByVal hash As String) As String
        Return Scalar(conn, "SELECT CONCAT(IF(DataUso IS NULL, '-', 'U'), IF(DataAnnullo IS NULL, '-', 'A')) FROM newsletter_conferme WHERE CodiceHash = '" & hash & "'")
    End Function

    Function Main(ByVal args As String()) As Integer
        Try
            Dim companyId As Integer = Integer.Parse(args(0))
            Dim siteBase As String = args(1)
            Dim tag As String = args(2)
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1"
            csb.Port = 13317UI
            csb.Database = LabSchema
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Password") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.SslMode = MySqlSslMode.Required
            csb.TlsVersion = "Tls12"
            csb.ConnectionTimeout = 8UI
            Dim cs As String = csb.ConnectionString
            Using conn As New MySqlConnection(cs)
                conn.Open()
                If Scalar(conn, "SELECT @@server_uuid") <> LabUuid OrElse Scalar(conn, "SELECT DATABASE()") <> LabSchema Then
                    Console.WriteLine("HARNESS_ERROR not the LAB")
                    Return 2
                End If
                Dim brand As New KeepStoreEmailBrandInfo()
                brand.CompanyName = "Negozio di prova"
                brand.SiteUrl = siteBase
                Dim emailA As String = "ks.optin.web." & tag & "@example.test"
                Dim emailB As String = "ks.optin.webfail." & tag & "@example.test"
                Dim emailC As String = "ks.optin.weblimit." & tag & "@example.test"

                ' H1 emissione riuscita: una e-mail, all'indirizzo giusto, dell'azienda giusta, con il link del sito e il codice; nel database solo l'impronta
                Dim ok As New FakeDelivery(True)
                Dim r As String = NewsletterConfirmationService.RequestConfirmation(conn, companyId, emailA, "Prova Web", siteBase, brand, ok)
                Check(r = NewsletterConfirmationService.ResultSent AndAlso ok.Requests.Count = 1, "H1 emissione: sent, una e-mail")
                Dim token As String = ""
                If ok.Requests.Count = 1 Then
                    Dim q As TenantEmailDeliveryRequest = ok.Requests(0)
                    Dim baseUri As New Uri(siteBase)
                    Dim pattern As String = Regex.Escape(baseUri.GetLeftPart(UriPartial.Authority) & "/newsletter-conferma.aspx?c=") & "([A-Za-z0-9_-]{43})"
                    Dim mText As Match = Regex.Match(q.PlainTextBody, pattern)
                    Dim mHtml As Match = Regex.Match(q.HtmlBody, pattern)
                    Check(q.AziendaId = companyId AndAlso q.ToRecipients.Count = 1 AndAlso q.ToRecipients(0).Address = emailA AndAlso q.CcRecipients.Count = 0 AndAlso q.BccRecipients.Count = 0,
                          "H1 destinatario e azienda giusti, nessuna copia")
                    Check(q.Classification = "NEWSLETTER_CONFIRMATION" AndAlso q.Subject.Contains("Negozio di prova") AndAlso q.Subject.Contains("newsletter"), "H1 classificazione e oggetto")
                    Check(mText.Success AndAlso mHtml.Success AndAlso mText.Groups(1).Value = mHtml.Groups(1).Value, "H1 link del sito con il codice nel testo e nell'HTML")
                    If mText.Success Then token = mText.Groups(1).Value
                End If
                Dim hashA As String = NewsletterConfirmationService.Sha256Hex(token)
                Check(token <> "" AndAlso RowState(conn, hashA) = "--" AndAlso Scalar(conn, "SELECT COUNT(*) FROM newsletter_conferme WHERE AziendeId = " & companyId & " AND Email = '" & emailA & "' AND CodiceHash = '" & hashA & "'") = "1",
                      "H2 richiesta aperta con l'impronta del codice dell'e-mail")
                Check(Scalar(conn, "SELECT COUNT(*) FROM newsletter_conferme WHERE CodiceHash = '" & token.Replace("'", "") & "'") = "0", "H2 codice in chiaro mai salvato")
                Check(Scalar(conn, "SELECT COUNT(*) FROM newsletter_iscritti WHERE AziendeId = " & companyId & " AND Email = '" & emailA & "'") = "0", "H2 nessuna iscrizione ne consenso prima della conferma")

                ' H3 invio fallito: annullata SOLO quella richiesta
                Dim bad As New FakeDelivery(False)
                r = NewsletterConfirmationService.RequestConfirmation(conn, companyId, emailB, "Prova Web", siteBase, brand, bad)
                Dim hashB As String = Scalar(conn, "SELECT CodiceHash FROM newsletter_conferme WHERE AziendeId = " & companyId & " AND Email = '" & emailB & "' ORDER BY Id DESC LIMIT 1")
                Check(r = NewsletterConfirmationService.ResultFailed AndAlso RowState(conn, hashB) = "-A" AndAlso RowState(conn, hashA) = "--", "H3 invio fallito: annullata solo la sua richiesta")

                ' H4 conferma con l'azienda sbagliata o con un codice malformato: -1, il codice resta valido
                Check(NewsletterConfirmationService.Confirm(cs, companyId + 1, token) = -1 AndAlso RowState(conn, hashA) = "--", "H4 codice di un'altra azienda: -1, resta valido")
                Check(NewsletterConfirmationService.Confirm(cs, companyId, "corto") = -1 AndAlso NewsletterConfirmationService.Confirm(cs, companyId, token & "x") = -1, "H4 codice malformato: -1")

                ' H5 limite: 3 richieste in 24 ore, la quarta non spedisce
                Dim lim As New FakeDelivery(True)
                Dim results As New List(Of String)()
                For i As Integer = 1 To 4
                    results.Add(NewsletterConfirmationService.RequestConfirmation(conn, companyId, emailC, "Prova Web", siteBase, brand, lim))
                Next
                Check(String.Join(",", results) = "sent,sent,sent,limited" AndAlso lim.Requests.Count = 3, "H5 quarta richiesta in 24 ore: limited, nessuna e-mail")

                ' H6 il registro non contiene indirizzi ne codici
                Dim joined As String = String.Join(vbLf, KeepStoreLog.Lines)
                Check(KeepStoreLog.Lines.Count > 0 AndAlso Not joined.Contains("@") AndAlso Not joined.Contains("example") AndAlso (token = "" OrElse Not joined.Contains(token)) AndAlso Not joined.Contains(hashA),
                      "H6 registro senza indirizzi, codici o impronte")

                Console.WriteLine("TOKEN_A=" & token)
                Console.WriteLine("EMAIL_A=" & emailA)
            End Using
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & " " & ex.Message)
            Return 3
        End Try
        Console.WriteLine("NEWSLETTER_CONFIRMATION_LAB total=" & total & " FAIL=" & failed)
        Return If(failed = 0, 0, 1)
    End Function
End Module
