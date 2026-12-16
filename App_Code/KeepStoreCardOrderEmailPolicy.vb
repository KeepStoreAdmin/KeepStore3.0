Option Strict On
Option Explicit On

Imports System
Imports System.Globalization
Imports MySql.Data.MySqlClient

' BANCASELLA-EMAIL-AFTER-PAYMENT-1A: carta con InviaEmailOrdinePrimaPagamento = 0 sul metodo. La conferma d'ordine (cliente e copia al negozio)
' non parte alla creazione, ma una sola volta quando la banca conferma il pagamento. Con il campo a 1 (predefinito) nulla cambia.
' Il modulo non usa sessione, contesto web ne configurazione: decisione pura e lettura sulla connessione ricevuta.

Public NotInheritable Class CardOrderEmailFacts
    Public Property DocumentId As Integer
    Public Property CompanyId As Integer
    Public Property UtentiId As Long
    Public Property LoginId As Long
    Public Property DocumentNumber As Long
End Class

Public NotInheritable Class KeepStoreCardOrderEmailPolicy
    Private Sub New()
    End Sub

    Public Const CardOnlineValue As Integer = 3
    Public Const QuoteDocumentType As Integer = 2

    ' Alla creazione: True = niente conferma adesso. Non dipende dal fatto che il lancio verso la banca riesca: un ordine non pagato non fa rumore.
    Public Shared Function DefersConfirmation(ByVal paymentOnline As Integer, ByVal sendEmailBeforePayment As Integer,
                                              ByVal documentType As Integer, ByVal hasCoupon As Boolean) As Boolean
        Return paymentOnline = CardOnlineValue AndAlso sendEmailBeforePayment = 0 AndAlso documentType > 0 AndAlso documentType <> QuoteDocumentType AndAlso Not hasCoupon
    End Function

    ' Dopo il pagamento: i fatti per comporre la conferma, oppure Nothing se non e dovuta. Ordine del sito, pagato, metodo carta con il campo a 0;
    ' l'accesso e quello che ha creato l'ordine (registro dei checkout) e deve essere del cliente e dell'azienda del documento.
    Public Shared Function LoadDue(ByVal connection As MySqlConnection, ByVal transaction As MySqlTransaction, ByVal documentId As Integer) As CardOrderEmailFacts
        If connection Is Nothing OrElse documentId <= 0 Then Return Nothing
        Const sql As String =
            "SELECT d.AziendeId, d.UtentiId, COALESCE(d.NDocumento,0), i.LoginId FROM documenti d " &
            "INNER JOIN pagamentitipo p ON p.id=d.PagamentiTipoId AND p.AziendeID=d.AziendeId " &
            "INNER JOIN ordini_web_idempotenza i ON i.DocumentiId=d.id " &
            "INNER JOIN vlogin v ON v.id=i.LoginId AND v.AziendeID=d.AziendeId AND v.utentiid=d.UtentiId " &
            "WHERE d.id=?id AND d.OrigineOrdine='WEB' AND COALESCE(d.Pagato,0)=1 AND COALESCE(d.TipoDocumentiId,0)<>2 " &
            "AND COALESCE(p.OnLine,0)=3 AND COALESCE(p.InviaEmailOrdinePrimaPagamento,1)=0 LIMIT 1"
        Using command As New MySqlCommand(sql, connection, transaction)
            command.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
            Using reader As MySqlDataReader = command.ExecuteReader()
                If Not reader.Read() Then Return Nothing
                Return New CardOrderEmailFacts() With {
                    .DocumentId = documentId,
                    .CompanyId = Convert.ToInt32(reader(0), CultureInfo.InvariantCulture),
                    .UtentiId = Convert.ToInt64(reader(1), CultureInfo.InvariantCulture),
                    .DocumentNumber = Convert.ToInt64(reader(2), CultureInfo.InvariantCulture),
                    .LoginId = Convert.ToInt64(reader(3), CultureInfo.InvariantCulture)
                }
            End Using
        End Using
    End Function
End Class
