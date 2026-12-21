Option Strict On
Option Explicit On

Imports System
Imports System.Data
Imports MySql.Data.MySqlClient

' Harness del task SITE-BANNER-SLOTS-1A: StorefrontBannerSlots REALE (App_Code), senza database.
' La query filtra per azienda e per Visibile=1, accetta solo le posizioni 3, 4 e 6, non parte senza azienda,
' e un errore qualunque diventa l'esito "errore", mai "vista assente" e mai un'eccezione verso la pagina.
Module StorefrontBannerSlotsHarness
    Private _failures As Integer

    Private Sub Check(ByVal condition As Boolean, ByVal code As String)
        If condition Then
            Console.WriteLine("PASS " & code)
        Else
            _failures += 1
            Console.WriteLine("FAIL " & code)
        End If
    End Sub

    Private Function Rejects(ByVal ParamArray positions() As Integer) As Boolean
        Try
            StorefrontBannerSlots.BuildSql(positions)
        Catch ex As ArgumentException
            Return True
        End Try
        Return False
    End Function

    Private Function Part(ByVal position As Integer) As String
        Return "(SELECT ID, Posizione, Ordinamento, Descrizione, Immagine, Sottotitolo, TestoPulsante, Link, Target " &
               "FROM vbannersito WHERE AziendeId=@companyId AND Visibile=1 AND Posizione=" & position.ToString() & " " &
               "ORDER BY Ordinamento, ID DESC LIMIT 60)"
    End Function

    Function Main() As Integer
        Try
            Return Run()
        Catch ex As Exception
            Console.WriteLine("FAIL X00 eccezione non prevista: " & ex.GetType().Name)
            Return 1
        End Try
    End Function

    Private Function Run() As Integer
        Dim tail As String = " ORDER BY Posizione, Ordinamento, ID DESC"

        ' Testo della query.
        Check(StorefrontBannerSlots.BuildSql(3, 4) = Part(3) & " UNION ALL " & Part(4) & tail, "Q01 posizioni 3 e 4: " & StorefrontBannerSlots.BuildSql(3, 4))
        Check(StorefrontBannerSlots.BuildSql(4, 3, 3) = StorefrontBannerSlots.BuildSql(3, 4), "Q02 doppioni e ordine normalizzati")
        Check(StorefrontBannerSlots.BuildSql(6) = Part(6) & tail, "Q03 una sola posizione")
        Check(Rejects() AndAlso Rejects(Nothing), "Q04 nessuna posizione rifiutata")
        Check(Rejects(5) AndAlso Rejects(0) AndAlso Rejects(-3) AndAlso Rejects(3, 7), "Q05 posizioni fuori elenco rifiutate")

        ' Senza azienda non parte nessuna query (la connessione non viene nemmeno guardata).
        Dim none As StorefrontBannerSlotsResult = StorefrontBannerSlots.Read(Nothing, 0, 3, 4)
        Check(none.Outcome = StorefrontBannerSlotsOutcome.Rows AndAlso none.Rows.Rows.Count = 0 AndAlso none.Failure Is Nothing, "R01 azienda 0: nessuna query, nessun banner")
        Dim negative As StorefrontBannerSlotsResult = StorefrontBannerSlots.Read(Nothing, -7, 3)
        Check(negative.Outcome = StorefrontBannerSlotsOutcome.Rows AndAlso negative.Rows.Rows.Count = 0, "R02 azienda negativa: nessuna query")
        Dim rejected As Boolean = False
        Try
            StorefrontBannerSlots.Read(Nothing, 0, 5)
        Catch ex As ArgumentException
            rejected = True
        End Try
        Check(rejected, "R03 posizione fuori elenco rifiutata anche senza azienda")

        ' Un errore qualunque (qui: server irraggiungibile) e l'esito "errore": mai "vista assente", mai un'eccezione.
        Dim failed As StorefrontBannerSlotsResult = Nothing
        Dim thrown As Boolean = False
        Using unreachable As New MySqlConnection("Server=127.0.0.1;Port=9;Database=ks_none;Uid=ks_none;Pwd=ks_none;Connection Timeout=2;SslMode=Disabled;Pooling=false")
            Try
                failed = StorefrontBannerSlots.Read(unreachable, 1, 3, 4)
            Catch ex As Exception
                thrown = True
            End Try
        End Using
        Check(Not thrown AndAlso failed IsNot Nothing AndAlso failed.Outcome = StorefrontBannerSlotsOutcome.Failed AndAlso failed.Failure IsNot Nothing AndAlso failed.Rows.Rows.Count = 0,
              "R04 errore di connessione: esito errore")

        ' Mappatura verso i nomi della pagina.
        Dim source As New DataTable()
        For Each name As String In New String() {"ID", "Posizione", "Ordinamento"}
            source.Columns.Add(name, GetType(Integer))
        Next
        For Each name As String In New String() {"Descrizione", "Immagine", "Sottotitolo", "TestoPulsante", "Link", "Target"}
            source.Columns.Add(name, GetType(String))
        Next
        source.Rows.Add(11, 3, 1, "Titolo A", " a.png ", "Sotto A", "Compra A", "articoli.aspx?q=a", "_parent")
        source.Rows.Add(12, 4, 1, "Titolo B", "b.png", DBNull.Value, DBNull.Value, DBNull.Value, DBNull.Value)
        source.Rows.Add(13, 3, 2, DBNull.Value, "c.png", "", "", "https://example.org/c", "_blank")
        source.Rows.Add(14, 6, 1, "Titolo D", DBNull.Value, "Sotto D", "Vai", "carrello.aspx", "_self")
        source.Rows.Add(15, DBNull.Value, 1, "Titolo E", "e.png", "", "", "", "")

        Dim slides As DataTable = StorefrontBannerSlots.ToBannerRows(source, 3)
        Check(slides.Rows.Count = 2 AndAlso CInt(slides.Rows(0)("id")) = 11 AndAlso CInt(slides.Rows(1)("id")) = 13, "M01 solo la posizione chiesta, nell'ordine della lettura")
        Dim a As DataRow = slides.Rows(0)
        Check(CStr(a("Caption")) = "Titolo A" AndAlso CStr(a("Image")) = "a.png" AndAlso CStr(a("LinkUrl")) = "articoli.aspx?q=a" AndAlso CStr(a("Target")) = "_parent" AndAlso
              CStr(a("Description")) = "Sotto A" AndAlso CStr(a("ButtonText")) = "Compra A", "M02 titolo, immagine, link, modo, sottotitolo e testo del pulsante")
        Dim c As DataRow = slides.Rows(1)
        Check(CStr(c("Caption")) = "" AndAlso CStr(c("Description")) = "" AndAlso CStr(c("ButtonText")) = "" AndAlso CStr(c("Target")) = "_blank", "M03 vuoti e NULL diventano stringa vuota")
        Dim pair As DataTable = StorefrontBannerSlots.ToBannerRows(source, 4)
        Check(pair.Rows.Count = 1 AndAlso CStr(pair.Rows(0)("LinkUrl")) = "" AndAlso CStr(pair.Rows(0)("Target")) = "" AndAlso CStr(pair.Rows(0)("ButtonText")) = "", "M04 NULL nella posizione 4")
        Dim cart As DataTable = StorefrontBannerSlots.ToBannerRows(source, 6)
        Check(cart.Rows.Count = 1 AndAlso CStr(cart.Rows(0)("Image")) = "", "M05 immagine NULL: riga tenuta con immagine vuota")
        Dim empty As DataTable = StorefrontBannerSlots.ToBannerRows(Nothing, 3)
        Check(empty.Rows.Count = 0 AndAlso empty.Columns.Contains("Caption") AndAlso empty.Columns.Contains("ButtonText") AndAlso empty.Columns.Contains("Description"), "M06 sorgente assente: tabella vuota con le colonne")
        Check(StorefrontBannerSlots.HomeSlideLimit = 24 AndAlso StorefrontBannerSlots.HomePairLimit = 2 AndAlso StorefrontBannerSlots.MaxRowsPerPosition = 60, "M07 limiti")

        Console.WriteLine(If(_failures = 0, "HARNESS_OK", "HARNESS_FAIL " & _failures.ToString()))
        Return If(_failures = 0, 0, 1)
    End Function
End Module
