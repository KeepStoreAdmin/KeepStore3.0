Option Strict Off
Option Explicit On
Imports System
Imports System.Collections.Generic
Imports System.Data
Imports System.IO
Imports MySql.Data.MySqlClient

' GESTIONALE-UTENTI-DB-1B. Prova sul LAB le due chiamate della registrazione del sito (registrazione.aspx.vb)
' alle routine Newutenti e Newutentiindirizzi: CommandType.StoredProcedure, parametri PER NOME nello stesso ordine
' del sorgente (Tools/Test-UtentiInternazionaliDb.ps1 li estrae dal file e li passa in KS_SITO_PARAMS), connettore
' con CheckParameters predefinito come il sito. Ogni parametro riceve un valore diverso e si controlla che sia
' finito nella sua colonna. Dati sintetici, UNA transazione sempre annullata: il LAB resta com era.
' Ambiente: KS_LAB_USER, KS_LAB_PWD, KS_LAB_DB, KS_SITO_PARAMS (file: una riga per chiamata, Routine|par1,par2,...).
Module UtentiInternazionaliSitoHarness
    Private Conn As MySqlConnection
    Private Trns As MySqlTransaction
    Private Ok As Integer = 0
    Private Ko As Integer = 0

    Private Sub Check(ByVal name As String, ByVal cond As Boolean, Optional ByVal detail As String = "")
        If cond Then
            Ok += 1
            Console.WriteLine("ok   " & name)
        Else
            Ko += 1
            Console.WriteLine("FAIL " & name & If(detail = "", "", " | " & detail))
        End If
    End Sub

    Private Function Query(ByVal sql As String, ParamArray args() As Object) As DataTable
        Dim dt As New DataTable()
        Using cmd As New MySqlCommand(sql, Conn, Trns)
            For i As Integer = 0 To args.Length - 1
                cmd.Parameters.AddWithValue("@p" & i.ToString(), args(i))
            Next
            Using da As New MySqlDataAdapter(cmd)
                da.Fill(dt)
            End Using
        End Using
        Return dt
    End Function

    ' Chiama la routine come fa la pagina e restituisce i valori passati (nome del parametro senza "par" -> valore atteso
    ' nella colonna); Nothing se la chiamata fallisce.
    Private Function Chiama(ByVal routine As String, ByVal nomi() As String, ByVal fissi As Dictionary(Of String, Object), ByVal prefisso As String, ByRef retVal As Object, ByRef errore As String) As Dictionary(Of String, String)
        Dim meta As DataTable = Query("SELECT LOWER(PARAMETER_NAME) AS n, DATA_TYPE AS t, COALESCE(CHARACTER_MAXIMUM_LENGTH, 0) AS l FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = @p0 AND PARAMETER_MODE = 'IN'", routine)
        Dim tipi As New Dictionary(Of String, DataRow)
        For Each r As DataRow In meta.Rows
            tipi(Convert.ToString(r("n"))) = r
        Next
        Dim attesi As New Dictionary(Of String, String)
        Try
            Using cmd As New MySqlCommand(routine, Conn, Trns)
                cmd.CommandType = CommandType.StoredProcedure
                For i As Integer = 0 To nomi.Length - 1
                    Dim nome As String = nomi(i)
                    Dim chiave As String = nome.ToLower()
                    If chiave = "parretval" Then
                        cmd.Parameters.AddWithValue("?" & nome, "0")
                        cmd.Parameters("?" & nome).Direction = ParameterDirection.Output
                        Continue For
                    End If
                    Dim valore As Object
                    If fissi.ContainsKey(chiave) Then
                        valore = fissi(chiave)
                    ElseIf Not tipi.ContainsKey(chiave) Then
                        valore = DBNull.Value
                    Else
                        Dim tipo As String = Convert.ToString(tipi(chiave)("t")).ToLower()
                        Dim lung As Integer = Convert.ToInt32(tipi(chiave)("l"))
                        If tipo.Contains("int") OrElse tipo = "decimal" OrElse tipo = "double" OrElse tipo = "float" Then
                            valore = 11 + i
                        ElseIf lung = 1 Then
                            valore = Chr(65 + (i Mod 26)).ToString()
                        Else
                            Dim testo As String = prefisso & i.ToString("00") & nome.Substring(3).ToUpper()
                            If lung > 0 AndAlso testo.Length > lung Then testo = testo.Substring(0, lung)
                            valore = testo
                        End If
                    End If
                    cmd.Parameters.AddWithValue("?" & nome, valore)
                    If tipi.ContainsKey(chiave) Then attesi(chiave.Substring(3)) = If(valore Is DBNull.Value, "<null>", Convert.ToString(valore, Globalization.CultureInfo.InvariantCulture))
                Next
                cmd.ExecuteNonQuery()
                retVal = cmd.Parameters("?parRetVal").Value
            End Using
            Return attesi
        Catch ex As Exception
            errore = ex.GetType().Name & ": " & ex.Message.Replace(vbCr, " ").Replace(vbLf, " ")
            Return Nothing
        End Try
    End Function

    Private Function Diff(ByVal dt As DataTable, ByVal attesi As Dictionary(Of String, String)) As String
        If dt.Rows.Count <> 1 Then Return "righe trovate " & dt.Rows.Count.ToString()
        Dim colonne As New Dictionary(Of String, DataColumn)
        For Each c As DataColumn In dt.Columns
            colonne(c.ColumnName.ToLower()) = c
        Next
        Dim bad As New List(Of String)
        For Each kv As KeyValuePair(Of String, String) In attesi
            If Not colonne.ContainsKey(kv.Key) Then
                bad.Add(kv.Key & ": colonna assente")
                Continue For
            End If
            Dim got As String = If(dt.Rows(0).IsNull(colonne(kv.Key)), "<null>", Convert.ToString(dt.Rows(0)(colonne(kv.Key)), Globalization.CultureInfo.InvariantCulture))
            If got <> kv.Value Then bad.Add(kv.Key & ": atteso " & kv.Value & " trovato " & got)
        Next
        Return String.Join("; ", bad)
    End Function

    Sub Main()
        Dim exitCode As Integer = 1
        Try
            Dim chiamate As New List(Of String())
            For Each riga As String In File.ReadAllLines(Environment.GetEnvironmentVariable("KS_SITO_PARAMS"))
                If riga.Trim() <> "" Then chiamate.Add(riga.Trim().Split("|"c))
            Next
            If chiamate.Count <> 3 OrElse chiamate(0)(0) <> "Newutenti" OrElse chiamate(1)(0) <> "Newutentiindirizzi" OrElse chiamate(2)(0) <> "Newutentiindirizzi" Then Throw New Exception("elenco delle chiamate non valido")
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1" : csb.Port = 13317UI
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Password") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.Database = Environment.GetEnvironmentVariable("KS_LAB_DB")
            csb.SslMode = MySqlSslMode.Required
            csb.Pooling = False
            Conn = New MySqlConnection(csb.ConnectionString)
            Conn.Open()
            Trns = Conn.BeginTransaction()
            Try
                Dim tag As String = Guid.NewGuid().ToString("N").Substring(0, 8)
                Dim codice As Integer = Convert.ToInt32(Query("SELECT COALESCE(MAX(Codice), 0) + 1000 AS c FROM utenti").Rows(0)("c"))
                Dim clientiPrima As Integer = Convert.ToInt32(Query("SELECT COUNT(*) AS c FROM utenti").Rows(0)("c"))
                Dim sediPrima As Integer = Convert.ToInt32(Query("SELECT COUNT(*) AS c FROM utentiindirizzi").Rows(0)("c"))
                Dim colonneNuove As Boolean = Convert.ToInt32(Query("SELECT COUNT(*) AS c FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Lingua', 'Eori')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa'))").Rows(0)("c")) = 3
                Console.WriteLine("INFO libreria=" & GetType(MySqlConnection).Assembly.GetName().Version.ToString() & " colonneNuove=" & colonneNuove.ToString())

                ' ===== S1: Newutenti come registrazione.aspx.vb (AggiungiUtente) =====
                Dim fissi As New Dictionary(Of String, Object) From {{"paraziendeid", 1}, {"parcodice", codice}, {"paremail", "ks-sito-" & tag & "@example.invalid"}, {"parnewsletter", 1}, {"parlingua", DBNull.Value}, {"pareori", DBNull.Value}}
                Dim ret As Object = Nothing
                Dim errore As String = ""
                Dim attesi As Dictionary(Of String, String) = Chiama("Newutenti", chiamate(0)(1).Split(","c), fissi, "C", ret, errore)
                Check("S1a la registrazione salva il cliente (Newutenti)", attesi IsNot Nothing, errore)
                If attesi Is Nothing Then Exit Try
                Dim cliente As DataTable = Query("SELECT * FROM utenti WHERE Codice = @p0 AND AziendeID = @p1 ORDER BY Id DESC LIMIT 1", codice, 1)
                Dim d As String = Diff(cliente, attesi)
                Check("S1b ogni valore del cliente nella sua colonna (" & attesi.Count.ToString() & " colonne)", d = "", d)
                Check("S1c un solo cliente in piu e id restituito = id della riga", cliente.Rows.Count = 1 AndAlso Convert.ToInt32(Query("SELECT COUNT(*) AS c FROM utenti").Rows(0)("c")) = clientiPrima + 1 AndAlso Convert.ToString(ret) = Convert.ToString(cliente.Rows(0)("Id")), "retval " & Convert.ToString(ret))
                If cliente.Rows.Count <> 1 Then Exit Try
                Dim idCliente As Integer = Convert.ToInt32(cliente.Rows(0)("Id"))
                If colonneNuove Then Check("S1d lingua ed EORI vuoti", cliente.Rows(0).IsNull("Lingua") AndAlso cliente.Rows(0).IsNull("Eori"))

                ' ===== S2 e S3: Newutentiindirizzi, i due rami di AggiungiUtenteIndirizzo =====
                For k As Integer = 1 To 2
                    Dim nome As String = If(k = 1, "S2 indirizzo di spedizione diverso", "S3 indirizzo uguale alla sede")
                    Dim fissiSede As New Dictionary(Of String, Object) From {{"parutenteid", idCliente}, {"parpredefinito", If(k = 1, 1, 0)}, {"parsospesa", 0}}
                    errore = ""
                    ret = Nothing
                    Dim attesiSede As Dictionary(Of String, String) = Chiama("Newutentiindirizzi", chiamate(k)(1).Split(","c), fissiSede, If(k = 1, "D", "E"), ret, errore)
                    Check(nome & ": la sede si salva (Newutentiindirizzi)", attesiSede IsNot Nothing, errore)
                    If attesiSede Is Nothing Then Continue For
                    Dim sede As DataTable = Query("SELECT * FROM utentiindirizzi WHERE UtenteId = @p0 AND RagioneSocialeA = @p1", idCliente, attesiSede("ragionesocialea"))
                    d = Diff(sede, attesiSede)
                    Check(nome & ": ogni valore nella sua colonna (" & attesiSede.Count.ToString() & " colonne)", d = "", d)
                    If colonneNuove AndAlso sede.Rows.Count = 1 Then Check(nome & ": sede attiva (Sospesa = 0)", Convert.ToString(sede.Rows(0)("Sospesa")) = "0")
                Next
                Check("S4 due sedi in piu, tutte del cliente di prova", Convert.ToInt32(Query("SELECT COUNT(*) AS c FROM utentiindirizzi").Rows(0)("c")) = sediPrima + 2 AndAlso Convert.ToInt32(Query("SELECT COUNT(*) AS c FROM utentiindirizzi WHERE UtenteId = @p0", idCliente).Rows(0)("c")) = 2)
            Finally
                Try : Trns.Rollback() : Catch : End Try
                Conn.Close()
            End Try
            If Ko = 0 Then exitCode = 0
        Catch ex As Exception
            Ko += 1
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & ": " & ex.Message.Replace(vbCr, " ").Replace(vbLf, " "))
        End Try
        Console.WriteLine("UTENTI_SITO_HARNESS OK=" & Ok.ToString() & " FAIL=" & Ko.ToString())
        Environment.Exit(exitCode)
    End Sub
End Module
