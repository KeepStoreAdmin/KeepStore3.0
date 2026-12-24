Option Strict Off
Option Explicit On
Imports System
Imports System.Collections.Generic
Imports System.Data
Imports MySql.Data.MySqlClient

' Emula sul LAB il salvataggio PER POSIZIONE del gestionale gia installato (stessa logica di
' HelpMe.AggiornaDati, MSqlConnection.ConfiguraParametriStored / ExecStoreTrnNoCommit / AggiornaDb,
' frmUtente.SalvaTestataCliente e frmListaUtenti2), con dati sintetici, dentro UNA transazione che
' alla fine viene sempre annullata: il LAB resta com era.
' Ambiente: KS_LAB_USER, KS_LAB_PWD, KS_LAB_DB; KS_REGISTRO = fresco (predefinito: rifa il registro
' dei parametri come AggiornaDb all avvio) oppure vecchio (registro lasciato com e: i salvataggi
' devono essere rifiutati senza scrivere) oppure misto (stato intermedio: colonne nuove gia presenti con
' i valori predefiniti e routine ancora vecchie: nessuna scrittura nella riga sbagliata);
' KS_CHECK = True|False (CheckParameters del connettore).
Module UtentiInternazionaliGestionaleHarness
    Private Conn As MySqlConnection
    Private Trns As MySqlTransaction
    Private ValorePar() As Object
    Private LastError As String = ""
    Private Ok As Integer = 0
    Private Ko As Integer = 0
    Private Const SqlFotoClienti As String = "SELECT CONCAT(COUNT(*), '-', COALESCE(SUM(CRC32(CONCAT_WS('|', Id, COALESCE(RagioneSociale,''), COALESCE(Telefono,''), COALESCE(Piva,''), COALESCE(Email,'')))),0)) FROM utenti"
    Private Const SqlFotoSedi As String = "SELECT CONCAT(COUNT(*), '-', COALESCE(SUM(CRC32(CONCAT_WS('|', id, COALESCE(UtenteId,0), COALESCE(RagioneSocialeA,''), COALESCE(TelefonoA,''), COALESCE(Predefinito,0)))),0)) FROM utentiindirizzi"
    Private ReadOnly Stores() As String = {"Newutenti", "Modutenti", "Newutentiindirizzi", "Modutentiindirizzi", "utente", "Utente_DatiIndirizzi"}

    Private Sub Check(ByVal name As String, ByVal cond As Boolean, Optional ByVal detail As String = "")
        If cond Then
            Ok += 1
            Console.WriteLine("ok   " & name)
        Else
            Ko += 1
            Console.WriteLine("FAIL " & name & If(detail = "", "", " | " & detail))
        End If
    End Sub

    Private Function Scalar(ByVal sql As String, ParamArray args() As Object) As Object
        Using cmd As New MySqlCommand(sql, Conn, Trns)
            For i As Integer = 0 To args.Length - 1
                cmd.Parameters.AddWithValue("@p" & i.ToString(), args(i))
            Next
            Return cmd.ExecuteScalar()
        End Using
    End Function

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

    ' --- MSqlConnection.AggiornaDb: ricostruzione del registro per una routine ---
    Private Sub RifaiRegistro(ByVal store As String)
        Dim dtParam As DataTable = Query("SELECT SPECIFIC_NAME, PARAMETER_NAME, DATA_TYPE, DTD_IDENTIFIER, PARAMETER_MODE FROM INFORMATION_SCHEMA.PARAMETERS WHERE SPECIFIC_NAME = @p0 AND SPECIFIC_SCHEMA = @p1 ORDER BY ORDINAL_POSITION", store, Conn.Database)
        Scalar("DELETE FROM sysparametristored WHERE nomestore = @p0", store)
        For Each r As DataRow In dtParam.Rows
            Dim digits As String = System.Text.RegularExpressions.Regex.Match(r("DTD_IDENTIFIER").ToString(), "\d+").Value
            If digits = "" Then digits = "-1"
            Scalar("INSERT INTO sysparametristored (nomestore, nomeparametro, tipo, lunghezza, direzione) VALUES (@p0, @p1, @p2, @p3, @p4)", store, r("PARAMETER_NAME"), r("DATA_TYPE"), digits, r("PARAMETER_MODE"))
        Next
    End Sub

    ' --- MSqlConnection.RecuperaParametri: il registro, nell ordine in cui e stato scritto ---
    Private Function RecuperaParametri(ByVal store As String) As DataTable
        Return Query("SELECT nomeparametro, tipo, lunghezza, direzione FROM sysparametristored WHERE nomestore = @p0 ORDER BY id", store)
    End Function

    ' --- MSqlConnection.ConfiguraParametriStored (righe 445-463) ---
    Private Function ConfiguraParametriStored(ByVal cmd As MySqlCommand, ByVal parametri As DataTable, ByVal valori() As Object) As Integer
        cmd.Parameters.Clear()
        cmd.CommandType = CommandType.StoredProcedure
        Dim lastIdx As Integer = -1
        Dim i As Integer = 0
        For Each rw As DataRow In parametri.Rows
            lastIdx += 1
            Dim nomePar As String = rw("nomeparametro")
            If rw("direzione").ToString().ToUpper() = "IN" Then
                cmd.Parameters.AddWithValue(nomePar, valori(i))
                cmd.Parameters(nomePar).Direction = ParameterDirection.Input
            Else
                cmd.Parameters.AddWithValue(nomePar, DBNull.Value)
                cmd.Parameters(nomePar).Direction = ParameterDirection.Output
            End If
            i += 1
        Next
        Return lastIdx
    End Function

    ' --- MSqlConnection.ExecStoreTrnNoCommit (righe 871-915) ---
    Private Function ExecStoreTrnNoCommit(ByVal storedName As String, ByVal valoreParametri() As Object) As Boolean
        Dim parametri As DataTable = RecuperaParametri(storedName)
        If parametri Is Nothing OrElse parametri.Rows.Count = 0 Then Return False
        Try
            Using cmd As New MySqlCommand(storedName, Conn, Trns)
                Dim lastIdx As Integer = ConfiguraParametriStored(cmd, parametri, valoreParametri)
                Dim righe As Integer = cmd.ExecuteNonQuery()
                Try
                    valoreParametri(lastIdx) = cmd.Parameters(lastIdx).Value
                Catch
                    valoreParametri(lastIdx) = -1
                End Try
                If righe = 0 AndAlso storedName.StartsWith("Mod") Then Return False
                Return True
            End Using
        Catch myEx As MySqlException
            LastError = myEx.Message
            Return False
        Catch ex As Exception
            LastError = ex.GetType().Name & ": " & ex.Message
            Return False
        End Try
    End Function

    ' --- MSqlConnection.GetDatatable(stored, valori) ---
    Private Function GetDatatable(ByVal storedName As String, ByVal valori() As Object) As DataTable
        Dim parametri As DataTable = RecuperaParametri(storedName)
        Dim dt As New DataTable()
        Using cmd As New MySqlCommand(storedName, Conn, Trns)
            ConfiguraParametriStored(cmd, parametri, valori)
            Using da As New MySqlDataAdapter(cmd)
                da.Fill(dt)
            End Using
        End Using
        Return dt
    End Function

    ' --- HelpMe.AggiornaDati (righe 6982-7009) ---
    Private Function AggiornaDati(ByVal nomeStore As String, ByVal rw As DataRow) As Boolean
        Dim i As Integer
        ReDim ValorePar(rw.Table.Columns.Count)
        For i = 1 To rw.Table.Columns.Count - 1
            ValorePar(i - 1) = rw(i)
        Next
        ValorePar(i - 1) = rw("Id").ToString
        Try
            Return ExecStoreTrnNoCommit(nomeStore, ValorePar)
        Catch ex As Exception
            LastError = ex.GetType().Name & ": " & ex.Message
            Return False
        End Try
    End Function

    ' HelpMe.AggiungiDati (righe 7024-7045): come AggiornaDati, usata da frmVisualizzaDati per le righe nuove
    Private Function AggiungiDati(ByVal nomeStore As String, ByVal rw As DataRow) As Boolean
        Dim i As Integer
        ReDim ValorePar(rw.Table.Columns.Count)
        For i = 1 To rw.Table.Columns.Count - 1
            ValorePar(i - 1) = rw(i)
        Next
        Try
            ValorePar(i - 1) = rw("Id").ToString
        Catch : End Try
        Try
            Return ExecStoreTrnNoCommit(nomeStore, ValorePar)
        Catch ex As Exception
            LastError = ex.GetType().Name & ": " & ex.Message
            Return False
        End Try
    End Function

    Private Function HasColumn(ByVal table As String, ByVal column As String) As Boolean
        Return Convert.ToInt32(Scalar("SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @p0 AND COLUMN_NAME = @p1", table, column)) = 1
    End Function

    Private Function RowText(ByVal dt As DataTable, ByVal skip As String) As String
        If dt.Rows.Count <> 1 Then Return "righe=" & dt.Rows.Count.ToString()
        Dim parts As New List(Of String)
        For Each c As DataColumn In dt.Columns
            If ("," & skip.ToLower() & ",").Contains("," & c.ColumnName.ToLower() & ",") Then Continue For
            parts.Add(c.ColumnName.ToLower() & "=" & If(dt.Rows(0).IsNull(c), "<null>", Convert.ToString(dt.Rows(0)(c), Globalization.CultureInfo.InvariantCulture)))
        Next
        Return String.Join("|", parts)
    End Function

    Private Function Diff(ByVal dt As DataTable, ByVal expected As Dictionary(Of String, String)) As String
        If dt.Rows.Count <> 1 Then Return "righe=" & dt.Rows.Count.ToString()
        Dim bad As New List(Of String)
        For Each kv As KeyValuePair(Of String, String) In expected
            If Not dt.Columns.Contains(kv.Key) Then
                bad.Add(kv.Key & " manca")
                Continue For
            End If
            Dim got As String = If(dt.Rows(0).IsNull(kv.Key), "<null>", Convert.ToString(dt.Rows(0)(kv.Key), Globalization.CultureInfo.InvariantCulture))
            If got <> kv.Value Then bad.Add(kv.Key & ": atteso " & kv.Value & " trovato " & got)
        Next
        Return String.Join("; ", bad)
    End Function

    Sub Main()
        Dim exitCode As Integer = 1
        Dim modoRegistro As String = If(Environment.GetEnvironmentVariable("KS_REGISTRO"), "fresco").ToLower()
        Dim checkPar As Boolean = Not String.Equals(Environment.GetEnvironmentVariable("KS_CHECK"), "False", StringComparison.OrdinalIgnoreCase)
        Try
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1" : csb.Port = 13317UI
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Password") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.Database = Environment.GetEnvironmentVariable("KS_LAB_DB")
            csb.SslMode = MySqlSslMode.Required
            csb.CheckParameters = checkPar
            csb.Pooling = False
            Conn = New MySqlConnection(csb.ConnectionString)
            Conn.Open()
            Trns = Conn.BeginTransaction()
            Try
                Dim nuovoCliente As Boolean = HasColumn("utenti", "Lingua") AndAlso HasColumn("utenti", "Eori")
                Dim nuovaSede As Boolean = HasColumn("utentiindirizzi", "Sospesa")
                Console.WriteLine("INFO libreria=" & GetType(MySqlConnection).Assembly.GetName().Version.ToString() & " registro=" & modoRegistro & " CheckParameters=" & checkPar.ToString() & " colonneNuoveCliente=" & nuovoCliente.ToString() & " colonnaNuovaSede=" & nuovaSede.ToString())
                If modoRegistro = "fresco" OrElse modoRegistro = "misto" Then
                    For Each s As String In Stores
                        RifaiRegistro(s)
                    Next
                End If

                Dim tag As String = Guid.NewGuid().ToString("N").Substring(0, 8).ToUpper()
                Dim marker As String = "KS PROVA UTENTI " & tag
                Dim piva As String = "9" & (Math.Abs(tag.GetHashCode()) Mod 1000000000).ToString("0000000000")
                Dim cf As String = ("KSPRV" & tag & "XXXXXXXX").Substring(0, 16)
                Dim prima As Integer = Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utenti"))
                Dim primaSedi As Integer = Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utentiindirizzi"))
                Dim vicini As String = Convert.ToString(Scalar(SqlFotoClienti))
                Dim viciniSedi As String = Convert.ToString(Scalar(SqlFotoSedi))

                ' ===== N1: cliente nuovo, come frmUtente (riga dalla routine utente, poi NewUtenti, poi sede con 14 valori fissi) =====
                ReDim ValorePar(1)
                ValorePar(0) = 0
                Dim dtNuovo As DataTable = Nothing
                Dim apri As Boolean = True
                Try
                    dtNuovo = GetDatatable("Utente", ValorePar)
                Catch ex As Exception
                    apri = False
                    LastError = ex.Message
                End Try
                Dim idCustomer As Integer = 0
                Dim salvatoN1 As Boolean = False
                Dim sedeN1 As Boolean = False
                Dim atteso As New Dictionary(Of String, String)
                If apri Then
                    Dim rw As DataRow = dtNuovo.NewRow
                    rw("Codice") = 987654
                    rw("Abilitato") = 1
                    rw("Privacy") = 1
                    rw("Canorder") = 1
                    rw("NewsLetter") = 1
                    rw("IvaTipo") = 2
                    rw("Privato") = 1
                    rw("Esigibilita") = "I"
                    rw("AziendeId") = 1
                    rw("UtentiTipoId") = 1
                    rw("RagioneSociale") = marker
                    rw("Piva") = piva
                    rw("Indirizzo") = "Via Prova 1"
                    rw("Citta") = "Citta Prova"
                    rw("Provincia") = "RM"
                    rw("Cap") = "00100"
                    rw("CodiceFiscale") = cf
                    rw("Telefono") = "T-0001"
                    rw("Cellulare") = "C-0002"
                    rw("Msn") = "M-0003"
                    rw("Skype") = "S-0004"
                    rw("Fax") = "F-0005"
                    rw("Email") = "prova-" & tag.ToLower() & "@example.invalid"
                    rw("Listino") = 3
                    rw("Url") = "u-0006"
                    rw("MagazziniID") = 1
                    rw("InfoNote") = "n-0007"
                    rw("genera_html_mail") = 0
                    rw("genera_html_ebay") = 0
                    rw("ContiId") = 0
                    rw("AbilitatoIvaReverseCharge") = 0
                    rw("Nazione") = "IT"
                    rw("email_pec") = "pec-0008"
                    rw("codice_sdi") = "SDI0009"
                    dtNuovo.Rows.Add(rw)
                    For Each c As DataColumn In dtNuovo.Columns
                        If c.ColumnName.ToLower() = "id" Then Continue For
                        atteso(c.ColumnName) = If(rw.IsNull(c), "<null>", Convert.ToString(rw(c), Globalization.CultureInfo.InvariantCulture))
                    Next
                    atteso("CognomeNome") = ""
                    ' frmUtente.SalvaTestataCliente, righe 381-404
                    If rw("cognomenome") Is DBNull.Value Then rw("cognomenome") = ""
                    salvatoN1 = AggiornaDati("NewUtenti", rw)
                    If salvatoN1 Then
                        idCustomer = ValorePar(UBound(ValorePar) - 1)
                        ReDim ValorePar(15)
                        ValorePar(0) = idCustomer
                        ValorePar(1) = rw("RagioneSociale")
                        ValorePar(2) = rw("CognomeNome")
                        ValorePar(3) = rw("Indirizzo")
                        ValorePar(4) = rw("Citta")
                        ValorePar(5) = rw("Cap")
                        ValorePar(6) = rw("Provincia")
                        ValorePar(7) = ""
                        ValorePar(8) = ""
                        ValorePar(9) = 1
                        ValorePar(10) = rw("Telefono")
                        ValorePar(11) = rw("Fax")
                        ValorePar(12) = rw("Cellulare")
                        ValorePar(13) = rw("Nazione")
                        sedeN1 = ExecStoreTrnNoCommit("Newutentiindirizzi", ValorePar)
                    End If
                End If

                If modoRegistro = "vecchio" AndAlso (nuovoCliente OrElse nuovaSede) Then
                    ' registro non aggiornato con le routine nuove: tutto deve essere rifiutato senza scrivere
                    Check("V1 cliente nuovo rifiutato col registro vecchio", Not salvatoN1, "salvato")
                    Dim idEsistente As Integer = Convert.ToInt32(Scalar("SELECT MIN(Id) FROM utenti"))
                    Dim dtV As DataTable = Query("SELECT * FROM utenti WHERE id=@p0", idEsistente)
                    dtV.Columns.Remove("DataRegistrazione")
                    dtV.Rows(0)("Telefono") = "T-STALE"
                    Check("V2 modifica cliente rifiutata col registro vecchio", Not AggiornaDati("ModUtenti", dtV.Rows(0)), "salvata")
                    Dim idSede As Integer = Convert.ToInt32(Scalar("SELECT MIN(id) FROM utentiindirizzi"))
                    Dim dtS As DataTable = Query("SELECT * FROM utentiindirizzi WHERE id=@p0", idSede)
                    dtS.Rows(0)("TelefonoA") = "TA-STALE"
                    Check("V3 modifica sede rifiutata col registro vecchio", Not AggiornaDati("Modutentiindirizzi", dtS.Rows(0)), "salvata")
                    Dim nr As DataRow = dtS.NewRow
                    nr("UtenteId") = dtS.Rows(0)("UtenteId")
                    nr("RagioneSocialeA") = marker
                    nr("Predefinito") = 0
                    dtS.Rows.Add(nr)
                    Dim sedeVecchia As Boolean = AggiornaDati("Newutentiindirizzi", nr)
                    Check("V4 sede nuova rifiutata col registro vecchio", Not sedeVecchia, "salvata")
                    Check("V5 nessuna riga cliente cambiata", Convert.ToString(Scalar(SqlFotoClienti)) = vicini)
                    Check("V6 nessuna sede cambiata", Convert.ToString(Scalar(SqlFotoSedi)) = viciniSedi)
                Else
                    Check("N1a la scheda del cliente nuovo si apre (routine utente)", apri, LastError)
                    Check("N1b NewUtenti salva", salvatoN1, LastError)
                    Dim idVero As Object = Scalar("SELECT Id FROM utenti WHERE RagioneSociale = @p0", marker)
                    Check("N1c id restituito = id della riga creata", idVero IsNot Nothing AndAlso idVero IsNot DBNull.Value AndAlso Convert.ToInt32(idVero) = idCustomer AndAlso idCustomer > 0, "restituito " & idCustomer.ToString())
                    Check("N1d una sola riga cliente in piu", Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utenti")) = prima + 1)
                    If nuovoCliente Then
                        atteso("Lingua") = "<null>"
                        atteso("Eori") = "<null>"
                    End If
                    Dim d As String = Diff(Query("SELECT * FROM utenti WHERE Id = @p0", idCustomer), atteso)
                    Check("N1e ogni valore del cliente nella sua colonna", d = "", d)
                    Check("N1f sede predefinita creata (14 valori fissi)", sedeN1, LastError)
                    Dim attesaSede As New Dictionary(Of String, String) From {{"UtenteId", idCustomer.ToString()}, {"RagioneSocialeA", marker}, {"NomeA", ""}, {"IndirizzoA", "Via Prova 1"}, {"CittaA", "Citta Prova"}, {"CapA", "00100"}, {"ProvinciaA", "RM"}, {"Zona", ""}, {"Note", ""}, {"Predefinito", "1"}, {"TelefonoA", "T-0001"}, {"FaxA", "F-0005"}, {"CellulareA", "C-0002"}, {"NazioneA", "IT"}}
                    If nuovaSede Then attesaSede("Sospesa") = "0"
                    d = Diff(Query("SELECT * FROM utentiindirizzi WHERE UtenteId = @p0", idCustomer), attesaSede)
                    Check("N1g ogni valore della sede nella sua colonna", d = "", d)

                    If modoRegistro = "misto" Then
                        ' colonne nuove coi valori predefiniti, routine vecchie: la modifica deve essere rifiutata e, annullata come fa
                        ' il gestionale quando il salvataggio fallisce, non deve restare nessuna riga cambiata
                        Dim fotoC As String = Convert.ToString(Scalar(SqlFotoClienti))
                        Dim fotoS As String = Convert.ToString(Scalar(SqlFotoSedi))
                        Scalar("SAVEPOINT ks_misto")
                        Dim dtM As DataTable = Query("SELECT * FROM utenti WHERE id=@p0", idCustomer)
                        dtM.Columns.Remove("DataRegistrazione")
                        dtM.Rows(0)("Telefono") = "T-MISTO"
                        Check("M1 modifica cliente rifiutata (routine vecchia, colonne nuove)", Not AggiornaDati("ModUtenti", dtM.Rows(0)), "salvata")
                        Scalar("ROLLBACK TO SAVEPOINT ks_misto")
                        ReDim ValorePar(1)
                        ValorePar(0) = idCustomer.ToString()
                        Dim dtMs As DataTable = GetDatatable("Utente_DatiIndirizzi", ValorePar)
                        dtMs.Rows(0)("TelefonoA") = "TA-MISTO"
                        Check("M2 modifica sede rifiutata (routine vecchia, colonna nuova)", Not AggiornaDati("Modutentiindirizzi", dtMs.Rows(0)), "salvata")
                        Scalar("ROLLBACK TO SAVEPOINT ks_misto")
                        Check("M3 nessun cliente cambiato", Convert.ToString(Scalar(SqlFotoClienti)) = fotoC)
                        Check("M4 nessuna sede cambiata", Convert.ToString(Scalar(SqlFotoSedi)) = fotoS)
                        Exit Try
                    End If

                    ' ===== N2: modifica cliente, come frmListaUtenti2 (SELECT *, via DataRegistrazione, ModUtenti) =====
                    If nuovoCliente Then Scalar("UPDATE utenti SET Lingua = 'en', Eori = 'KSEORI0001' WHERE Id = @p0", idCustomer)
                    Dim primaRiga As String = RowText(Query("SELECT * FROM utenti WHERE Id = @p0", idCustomer), "telefono")
                    Dim dtMod As DataTable = Query("SELECT * FROM utenti WHERE id=@p0", idCustomer)
                    dtMod.Columns.Remove("DataRegistrazione")
                    dtMod.Rows(0)("Telefono") = "T-9999"
                    Dim salvatoN2 As Boolean = AggiornaDati("ModUtenti", dtMod.Rows(0))
                    Check("N2a ModUtenti salva", salvatoN2, LastError)
                    Dim dopo As DataTable = Query("SELECT * FROM utenti WHERE Id = @p0", idCustomer)
                    Check("N2b il telefono e cambiato", dopo.Rows.Count = 1 AndAlso Convert.ToString(dopo.Rows(0)("Telefono")) = "T-9999")
                    Check("N2c tutte le altre colonne invariate (anche Lingua ed Eori)", RowText(dopo, "telefono") = primaRiga, RowText(dopo, "telefono"))
                    Check("N2d nessun altro cliente toccato", Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utenti WHERE Telefono = 'T-9999'")) = 1)

                    ' ===== N3: sedi, come frmListaUtenti2 (Utente_DatiIndirizzi, Mod e New) =====
                    Dim idSede1 As Integer = Convert.ToInt32(Scalar("SELECT id FROM utentiindirizzi WHERE UtenteId = @p0", idCustomer))
                    If nuovaSede Then Scalar("UPDATE utentiindirizzi SET Sospesa = 1 WHERE id = @p0", idSede1)
                    Dim primaSede As String = RowText(Query("SELECT * FROM utentiindirizzi WHERE id = @p0", idSede1), "telefonoa")
                    ReDim ValorePar(1)
                    ValorePar(0) = idCustomer.ToString()
                    Dim dtSedi As DataTable = GetDatatable("Utente_DatiIndirizzi", ValorePar)
                    Check("N3a la griglia delle sedi carica una riga", dtSedi.Rows.Count = 1, "righe " & dtSedi.Rows.Count.ToString())
                    dtSedi.Rows(0)("TelefonoA") = "TA-7777"
                    Dim storeS As String = "Modutentiindirizzi"
                    If dtSedi.Rows(0)("id").ToString = String.Empty Then storeS = "Newutentiindirizzi"
                    Check("N3b Modutentiindirizzi salva", AggiornaDati(storeS, dtSedi.Rows(0)), LastError)
                    Dim sedeDopo As DataTable = Query("SELECT * FROM utentiindirizzi WHERE id = @p0", idSede1)
                    Check("N3c il telefono della sede e cambiato", Convert.ToString(sedeDopo.Rows(0)("TelefonoA")) = "TA-7777")
                    Check("N3d le altre colonne della sede invariate (anche Sospesa)", RowText(sedeDopo, "telefonoa") = primaSede, RowText(sedeDopo, "telefonoa"))
                    Dim nr As DataRow = dtSedi.NewRow
                    nr("UtenteId") = idCustomer
                    nr("RagioneSocialeA") = marker & " SEDE2"
                    nr("NomeA") = "N-01"
                    nr("IndirizzoA") = "Via Seconda 2"
                    nr("CittaA") = "Citta Due"
                    nr("CapA") = "20100"
                    nr("ProvinciaA") = "MI"
                    nr("Zona") = "Zona Prova"
                    nr("Note") = "note-02"
                    nr("Predefinito") = 0
                    nr("TelefonoA") = "TB-03"
                    nr("FaxA") = "FB-04"
                    nr("CellulareA") = "CB-05"
                    nr("NazioneA") = "IT"
                    dtSedi.Rows.Add(nr)
                    storeS = "Modutentiindirizzi"
                    If nr("id").ToString = String.Empty Then storeS = "Newutentiindirizzi"
                    Check("N3e la sede nuova passa da Newutentiindirizzi", storeS = "Newutentiindirizzi")
                    Check("N3f Newutentiindirizzi salva", AggiornaDati(storeS, nr), LastError)
                    Dim attesa2 As New Dictionary(Of String, String) From {{"UtenteId", idCustomer.ToString()}, {"RagioneSocialeA", marker & " SEDE2"}, {"NomeA", "N-01"}, {"IndirizzoA", "Via Seconda 2"}, {"CittaA", "Citta Due"}, {"CapA", "20100"}, {"ProvinciaA", "MI"}, {"Zona", "Zona Prova"}, {"Note", "note-02"}, {"Predefinito", "0"}, {"TelefonoA", "TB-03"}, {"FaxA", "FB-04"}, {"CellulareA", "CB-05"}, {"NazioneA", "IT"}}
                    If nuovaSede Then attesa2("Sospesa") = "0"
                    d = Diff(Query("SELECT * FROM utentiindirizzi WHERE UtenteId = @p0 AND RagioneSocialeA = @p1", idCustomer, marker & " SEDE2"), attesa2)
                    Check("N3g ogni valore della sede nuova nella sua colonna", d = "", d)
                    Check("N3h due sedi per il cliente, due in piu in tutto", Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utentiindirizzi WHERE UtenteId = @p0", idCustomer)) = 2 AndAlso Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utentiindirizzi")) = primaSedi + 2)
                    Check("N3i nessuna altra sede toccata", Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utentiindirizzi WHERE TelefonoA = 'TA-7777'")) = 1)

                    ' ===== N4: sedi scelte dal documento, come frmVisualizzaDati (Select * from utentiindirizzi, AggiungiDati e AggiornaDati) =====
                    Dim dtV As DataTable = Query("Select * from utentiindirizzi where utenteid=@p0 ORDER BY id", idCustomer)
                    Dim nv As DataRow = dtV.NewRow
                    nv("UtenteId") = idCustomer
                    nv("RagioneSocialeA") = marker & " SEDE3"
                    nv("NomeA") = "N-31"
                    nv("IndirizzoA") = "Via Terza 3"
                    nv("CittaA") = "Citta Tre"
                    nv("CapA") = "30100"
                    nv("ProvinciaA") = "VE"
                    nv("Zona") = "Zona Tre"
                    nv("Note") = "note-32"
                    nv("Predefinito") = 0
                    nv("TelefonoA") = "TC-33"
                    nv("FaxA") = "FC-34"
                    nv("CellulareA") = "CC-35"
                    nv("NazioneA") = "IT"
                    dtV.Rows.Add(nv)
                    Check("N4a AggiungiDati salva la sede nuova", AggiungiDati("Newutentiindirizzi", nv), LastError)
                    Dim attesa3 As New Dictionary(Of String, String) From {{"UtenteId", idCustomer.ToString()}, {"RagioneSocialeA", marker & " SEDE3"}, {"NomeA", "N-31"}, {"IndirizzoA", "Via Terza 3"}, {"CittaA", "Citta Tre"}, {"CapA", "30100"}, {"ProvinciaA", "VE"}, {"Zona", "Zona Tre"}, {"Note", "note-32"}, {"Predefinito", "0"}, {"TelefonoA", "TC-33"}, {"FaxA", "FC-34"}, {"CellulareA", "CC-35"}, {"NazioneA", "IT"}}
                    If nuovaSede Then attesa3("Sospesa") = "0"
                    d = Diff(Query("SELECT * FROM utentiindirizzi WHERE UtenteId = @p0 AND RagioneSocialeA = @p1", idCustomer, marker & " SEDE3"), attesa3)
                    Check("N4b ogni valore della sede nuova nella sua colonna", d = "", d)
                    Dim primaV As String = RowText(Query("SELECT * FROM utentiindirizzi WHERE id = @p0", idSede1), "faxa")
                    dtV.Rows(0)("FaxA") = "FX-4444"
                    Check("N4c AggiornaDati modifica la sede dalla stessa griglia", Convert.ToInt32(dtV.Rows(0)("id")) = idSede1 AndAlso AggiornaDati("Modutentiindirizzi", dtV.Rows(0)), LastError)
                    Dim dopoV As DataTable = Query("SELECT * FROM utentiindirizzi WHERE id = @p0", idSede1)
                    Check("N4d fax cambiato, altre colonne invariate (anche Sospesa)", Convert.ToString(dopoV.Rows(0)("FaxA")) = "FX-4444" AndAlso RowText(dopoV, "faxa") = primaV, RowText(dopoV, "faxa"))
                    Check("N4e tre sedi per il cliente, una sola col fax nuovo", Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utentiindirizzi WHERE UtenteId = @p0", idCustomer)) = 3 AndAlso Convert.ToInt32(Scalar("SELECT COUNT(*) FROM utentiindirizzi WHERE FaxA = 'FX-4444'")) = 1)
                End If
            Finally
                Try : Trns.Rollback() : Catch : End Try
                Conn.Close()
            End Try
            If Ko = 0 Then exitCode = 0
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & ": " & ex.Message.Replace(vbCr, " ").Replace(vbLf, " "))
        End Try
        Console.WriteLine("UTENTI_GESTIONALE_HARNESS registro=" & modoRegistro & " OK=" & Ok.ToString() & " FAIL=" & Ko.ToString())
        Environment.Exit(exitCode)
    End Sub
End Module
