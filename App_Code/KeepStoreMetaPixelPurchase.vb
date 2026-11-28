Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.Web
Imports System.Web.SessionState
Imports MySql.Data.MySqlClient

' META-PIXEL-1C. Dati e marcatore dell'evento Purchase di Meta. Il marcatore di sessione (separato da quello delle Recensioni di Google) lo scrive il checkout subito dopo il commit
' di un ORDINE (tipo 4) e solo con l'interruttore acceso. La pagina d'ordine (ricevuta ordine.aspx?c=... o documentidettaglio.aspx) carica i dati dal DATABASE con TryLoad e li
' deposita in Context.Items SENZA consumare nulla: il marcatore lo consuma il solo Page.master, dopo che la CSP e lo snippet sono stati assegnati davvero (consenso assente,
' CSP rifiutata, pagina diversa = il marcatore resta e l'evento puo partire alla prossima visita utile). Condizione: ordine offline oppure online con Pagato=1; mai da payreturn.
Public NotInheritable Class KeepStoreMetaPixelPurchase
    Private Sub New()
    End Sub

    Public Const PendingSessionKey As String = "KeepStore:MetaPixel:Purchase"

    Public Shared Sub MarkPending(ByVal session As HttpSessionState, ByVal companyId As Integer, ByVal utentiId As Long, ByVal documentId As Integer)
        Try
            If Not KeepStoreMetaPixel.IsEnabled() Then Return
            Dim key As String = KeepStoreGoogleCustomerReviews.PendingKey(companyId, utentiId, documentId)
            If session Is Nothing OrElse key.Length = 0 Then Return
            session(PendingSessionKey) = KeepStoreGoogleCustomerReviews.PendingAdd(Convert.ToString(session(PendingSessionKey)), key)
        Catch
            ' Mai un impatto sul checkout.
        End Try
    End Sub

    Public Shared Function IsPending(ByVal session As HttpSessionState, ByVal companyId As Integer, ByVal utentiId As Long, ByVal documentId As Integer) As Boolean
        Try
            If session Is Nothing Then Return False
            Return KeepStoreGoogleCustomerReviews.PendingContains(Convert.ToString(session(PendingSessionKey)), KeepStoreGoogleCustomerReviews.PendingKey(companyId, utentiId, documentId))
        Catch
            Return False
        End Try
    End Function

    Public Shared Sub ClearPending(ByVal session As HttpSessionState, ByVal companyId As Integer, ByVal utentiId As Long, ByVal documentId As Integer)
        Try
            If session Is Nothing Then Return
            session(PendingSessionKey) = KeepStoreGoogleCustomerReviews.PendingRemove(Convert.ToString(session(PendingSessionKey)), KeepStoreGoogleCustomerReviews.PendingKey(companyId, utentiId, documentId))
        Catch
        End Try
    End Sub

    ' I dati dell'evento per UN documento gia autorizzato dal chiamante (utente e azienda della richiesta), oppure Nothing. Non consuma il marcatore e non lancia mai.
    Public Shared Function TryLoad(ByVal conn As MySqlConnection, ByVal session As HttpSessionState, ByVal documentId As Integer, ByVal utentiId As Long, ByVal companyId As Integer) As KeepStoreMetaPixel.PurchaseData
        Try
            If conn Is Nothing OrElse Not KeepStoreMetaPixel.IsEnabled() Then Return Nothing
            If Not IsPending(session, companyId, utentiId, documentId) Then Return Nothing

            Dim documentType As Integer = 0
            Dim online As Boolean = False
            Dim paid As Boolean = False
            Dim total As Decimal = 0D
            Using cmd As New MySqlCommand(
                "SELECT d.TipoDocumentiId AS tipo, CAST(COALESCE(d.Pagato,0) AS SIGNED) AS pagato, CAST(COALESCE(p.OnLine,0) AS SIGNED) AS online, " &
                "CAST(COALESCE(pie.TotaleDocumento,0) AS DECIMAL(15,5)) AS totale " &
                "FROM documenti d " &
                "LEFT JOIN pagamentitipo p ON p.id = d.PagamentiTipoId " &
                "LEFT JOIN documentipie pie ON pie.DocumentiId = d.id " &
                "WHERE d.id=?id AND d.UtentiId=?uid AND d.AziendeId=?aziendaId LIMIT 1", conn)
                cmd.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                cmd.Parameters.Add("?uid", MySqlDbType.Int64).Value = utentiId
                cmd.Parameters.Add("?aziendaId", MySqlDbType.Int32).Value = companyId
                Using dr As MySqlDataReader = cmd.ExecuteReader()
                    If Not dr.Read() Then Return Nothing
                    documentType = Convert.ToInt32(dr("tipo"), CultureInfo.InvariantCulture)
                    paid = (Convert.ToInt32(dr("pagato"), CultureInfo.InvariantCulture) = 1)
                    online = (Convert.ToInt32(dr("online"), CultureInfo.InvariantCulture) <> 0)
                    total = Convert.ToDecimal(dr("totale"), CultureInfo.InvariantCulture)
                End Using
            End Using
            If Not KeepStoreMetaPixel.IsPurchaseAllowed(documentType, online, paid) Then Return Nothing

            Dim articleIds As New List(Of Integer)()
            Using cmd As New MySqlCommand(
                "SELECT ArticoliId FROM vdocumentirighe WHERE DocumentiId=?id AND COALESCE(SpGratis,0)=0 AND COALESCE(ArticoliId,0)>0 ORDER BY id", conn)
                cmd.Parameters.Add("?id", MySqlDbType.Int32).Value = documentId
                Using dr As MySqlDataReader = cmd.ExecuteReader()
                    While dr.Read()
                        articleIds.Add(Convert.ToInt32(dr("ArticoliId"), CultureInfo.InvariantCulture))
                    End While
                End Using
            End Using
            Return New KeepStoreMetaPixel.PurchaseData(documentId, companyId, utentiId, total, articleIds)
        Catch
            Return Nothing
        End Try
    End Function

    ' Per le pagine d'ordine: carica e deposita; con dati depositati la risposta non si memorizza (l'indirizzo porta il token o l'id del documento).
    Public Shared Sub TryDeposit(ByVal conn As MySqlConnection, ByVal context As HttpContext, ByVal documentId As Integer, ByVal utentiId As Long, ByVal companyId As Integer)
        Try
            If context Is Nothing Then Return
            Dim data As KeepStoreMetaPixel.PurchaseData = TryLoad(conn, context.Session, documentId, utentiId, companyId)
            If data Is Nothing Then Return
            KeepStoreMetaPixel.DepositPurchase(context.Items, data)
            context.Response.Cache.SetCacheability(HttpCacheability.Private)
            context.Response.Cache.SetNoStore()
        Catch
        End Try
    End Sub
End Class
