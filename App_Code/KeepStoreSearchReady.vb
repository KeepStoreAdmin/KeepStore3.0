Imports System
Imports System.Collections.Generic
Imports System.Configuration
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text
Imports System.Threading
Imports System.Web
Imports MySql.Data.MySqlClient

' SITE-SEARCH-LEARNING-1A: risultati pronti della ricerca del catalogo e registro compatto delle ricerche.
' Risultati pronti: per frase (intera, come la scrive il cliente dopo NormalizeQuery) e listino si salva in UNA riga di ks_ricerche_pronte
' l'elenco degli articoli trovati con le sole chiavi testuali della rilevanza ([[id,ExactId,IdTier,Coverage,HeadRank,TextScore],...]).
' La riga vale solo se la firma del catalogo (testi, abilitazioni, livelli, righe dei listini) e uguale a quella del calcolo: ogni modifica
' fatta nel gestionale la rende vecchia entro FirmaSecondi. Prezzi, giacenze, offerte, visite e listino restano letti dal vivo dalla pagina.
' Il calcolo e una SELECT semplice (nessun blocco) seguita da un solo upsert (la riga e sempre completa) e gira in coda, fuori dalla pagina.
' Registro: una riga per azienda e frase in ks_ricerche (conteggio, ultimi risultati, date), al massimo una volta per sessione e frase.
' Tabelle assenti o qualunque errore: la pagina usa il percorso di sempre. Interruttore: appSettings KeepStoreSearchReadyEnabled=false.
Public NotInheritable Class KeepStoreSearchReady

    ' Da cambiare quando cambiano le espressioni testuali della rilevanza in articoli.aspx.vb o KeepStoreSearchHeadRank: invalida tutto.
    Public Const AlgorithmVersion As String = "search-ready-2"
    Public Const MaximumArticles As Integer = 5000
    Public Const FirmaSecondi As Integer = 60
    Private Const MaximumPendingJobs As Integer = 4
    Private Const TableMissingRetryMinutes As Integer = 5
    Private Const MaximumPhraseLength As Integer = 120

    ' Firma del catalogo: tutto cio da cui dipendono l'insieme trovato e le chiavi testuali (vsuperarticoli: articoli, marche e cinque
    ' livelli in LEFT JOIN con le loro abilitazioni; righe dei listini per il filtro Nlistino). I testi lunghi entrano come CRC32.
    Public Const SignatureSql As String =
        "SELECT CONCAT_WS(':'," &
        " (SELECT COUNT(*) FROM articoli)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Abilitato,Codice,Ean,Descrizione1,Descrizione2,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,SottogruppiId," &
        "CRC32(COALESCE(DescrizioneLunga,'')),CRC32(COALESCE(DescrizioneHTML,''))))) FROM articoli)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Descrizione,Abilitato))) FROM marche)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Descrizione,Abilitato))) FROM settori)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Descrizione,Abilitato))) FROM categorie)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Descrizione,Abilitato))) FROM tipologie)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Descrizione,Abilitato))) FROM gruppi)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',id,Descrizione,Abilitato))) FROM sottogruppi)," &
        " (SELECT COUNT(*) FROM articoli_listini)," &
        " (SELECT BIT_XOR(CRC32(CONCAT_WS('|',ArticoliId,NListino))) FROM articoli_listini)) AS Firma"

    Private Const ReadSql As String = "SELECT Firma, Articoli, Risultati FROM ks_ricerche_pronte WHERE Chiave=@chiave"
    Private Const UpsertSql As String =
        "INSERT INTO ks_ricerche_pronte (Chiave, NListino, Firma, Articoli, Risultati, DataCalcolo) VALUES (@chiave, @listino, @firma, @articoli, @risultati, NOW())" &
        " ON DUPLICATE KEY UPDATE Firma=VALUES(Firma), Articoli=VALUES(Articoli), Risultati=VALUES(Risultati), DataCalcolo=VALUES(DataCalcolo)"
    Private Const LogSql As String =
        "INSERT INTO ks_ricerche (AziendeId, Chiave, Frase, Conteggio, UltimiRisultati, PrimaData, UltimaData) VALUES (@azienda, @chiave, @frase, 1, @risultati, NOW(), NOW())" &
        " ON DUPLICATE KEY UPDATE Conteggio=Conteggio+1, UltimiRisultati=IF(@risultati<0, UltimiRisultati, @risultati), UltimaData=NOW()"
    Private Const PruneReadySql As String = "DELETE FROM ks_ricerche_pronte WHERE DataCalcolo < NOW() - INTERVAL 2 DAY LIMIT 500"
    Private Const PruneLogSql As String = "DELETE FROM ks_ricerche WHERE UltimaData < NOW() - INTERVAL 180 DAY LIMIT 500"

    ' Colonne della lettura con JSON_TABLE: il parametro ?ksReady porta l'elenco della riga pronta. Nomi propri: nessuna colonna ambigua nella SELECT.
    Public Const ReadyJoinSql As String =
        " INNER JOIN JSON_TABLE(?ksReady, '$[*]' COLUMNS(KsReadyId INT PATH '$[0]', KsReadyExact INT PATH '$[1]', KsReadyTier INT PATH '$[2]'," &
        " KsReadyCoverage INT PATH '$[3]', KsReadyHead INT PATH '$[4]', KsReadyText BIGINT PATH '$[5]')) ks_ready ON ks_ready.KsReadyId=vsuperarticoli.id "

    Private Shared _signature As String
    Private Shared _signatureTicks As Long
    Private ReadOnly Shared SignatureLock As New Object()
    Private Shared _pendingJobs As Integer
    Private Shared _computing As Integer
    Private Shared _tablesMissingUntilTicks As Long
    Private Shared _lastPruneTicks As Long
    Private Shared _lastDropLogTicks As Long

    Private Sub New()
    End Sub

    Public NotInheritable Class ReadyResult
        Public Property Ids As List(Of Integer)
        Public Property Json As String
    End Class

    ' Dati del calcolo raccolti nella richiesta (mai oggetti della pagina dentro la coda).
    Public NotInheritable Class ComputeRequest
        Public Property Key As String
        Public Property NListino As Integer
        Public Property Sql As String
        Public Property Parameters As List(Of KeyValuePair(Of String, Object))
    End Class

    Public Shared Function Enabled() As Boolean
        Dim value As String = ConfigurationManager.AppSettings("KeepStoreSearchReadyEnabled")
        If String.IsNullOrWhiteSpace(value) Then Return True
        Return Not String.Equals(value.Trim(), "false", StringComparison.OrdinalIgnoreCase)
    End Function

    Public Shared Function Key(ByVal nListino As Integer, ByVal phrase As String) As String
        Return Sha256Hex(AlgorithmVersion & "|" & nListino.ToString(CultureInfo.InvariantCulture) & "|" & If(phrase, String.Empty))
    End Function

    ' Chiave del registro: la frase in minuscolo, senza spazi in piu (le ricerche "A30" e "a30" si contano insieme).
    Public Shared Function LogPhrase(ByVal phrase As String) As String
        Dim p As String = If(phrase, String.Empty).Trim().ToLowerInvariant()
        If p.Length > MaximumPhraseLength Then p = p.Substring(0, MaximumPhraseLength)
        Return p
    End Function

    Public Shared Function Sha256Hex(ByVal value As String) As String
        Using sha As SHA256 = SHA256.Create()
            Dim hash As Byte() = sha.ComputeHash(Encoding.UTF8.GetBytes(If(value, String.Empty)))
            Dim sb As New StringBuilder(64)
            For Each b As Byte In hash
                sb.Append(b.ToString("x2", CultureInfo.InvariantCulture))
            Next
            Return sb.ToString()
        End Using
    End Function

    ' Richiesta che puo scrivere (registro e calcolo): GET senza postback ne prefetch, sessione gia esistente, nessun programma automatico.
    Public Shared Function IsEligibleRequest(ByVal context As HttpContext, ByVal isPostBack As Boolean) As Boolean
        If context Is Nothing OrElse isPostBack Then Return False
        Dim request As HttpRequest = context.Request
        If request Is Nothing OrElse Not String.Equals(request.HttpMethod, "GET", StringComparison.OrdinalIgnoreCase) Then Return False
        If String.Equals(request.Headers("Purpose"), "prefetch", StringComparison.OrdinalIgnoreCase) OrElse
           String.Equals(request.Headers("Sec-Purpose"), "prefetch", StringComparison.OrdinalIgnoreCase) Then Return False
        If context.Session Is Nothing OrElse context.Session.IsNewSession Then Return False
        Return Not IsAutomatedAgent(request.UserAgent)
    End Function

    Public Shared Function IsAutomatedAgent(ByVal userAgent As String) As Boolean
        If String.IsNullOrWhiteSpace(userAgent) Then Return True
        Dim ua As String = userAgent.ToLowerInvariant()
        For Each marker As String In New String() {"bot", "crawl", "spider", "slurp", "curl", "wget", "python", "httpclient", "headless", "java/", "go-http", "okhttp", "libwww", "scrapy", "facebookexternalhit", "preview"}
            If ua.Contains(marker) Then Return True
        Next
        Return False
    End Function

    ' Frase registrabile: non vuota e senza "@" (un indirizzo e-mail non si conserva).
    Public Shared Function IsLoggablePhrase(ByVal phrase As String) As Boolean
        Dim p As String = LogPhrase(phrase)
        Return p.Length > 0 AndAlso p.IndexOf("@"c) < 0
    End Function

    Private Shared Function TablesKnownMissing() As Boolean
        Return DateTime.UtcNow.Ticks < Interlocked.Read(_tablesMissingUntilTicks)
    End Function

    Private Shared Sub NoteError(ByVal ex As Exception, ByVal what As String)
        Dim mysql As MySqlException = TryCast(ex, MySqlException)
        If mysql IsNot Nothing AndAlso mysql.Number = 1146 Then
            ' Tabelle non ancora create (script del PO non eseguito): percorso di sempre, nessun registro ripetuto per qualche minuto.
            Interlocked.Exchange(_tablesMissingUntilTicks, DateTime.UtcNow.AddMinutes(TableMissingRetryMinutes).Ticks)
            Return
        End If
        Try
            KeepStoreLog.Error("search-ready", what & " Error type: " & ex.GetType().Name & ".", Nothing, Nothing)
        Catch
        End Try
    End Sub

    ' Firma del catalogo, rinnovata al massimo ogni FirmaSecondi. Nothing in caso di errore.
    Public Shared Function CurrentSignature(ByVal connectionString As String) As String
        Dim nowTicks As Long = DateTime.UtcNow.Ticks
        SyncLock SignatureLock
            If _signature IsNot Nothing AndAlso nowTicks - _signatureTicks < TimeSpan.TicksPerSecond * FirmaSecondi Then Return _signature
        End SyncLock
        Dim fresh As String = ComputeSignature(connectionString)
        If fresh Is Nothing Then Return Nothing
        SyncLock SignatureLock
            _signature = fresh
            _signatureTicks = nowTicks
        End SyncLock
        Return fresh
    End Function

    Private Shared Function ComputeSignature(ByVal connectionString As String) As String
        Try
            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                Using cmd As New MySqlCommand(SignatureSql, conn)
                    cmd.CommandTimeout = 10
                    Dim text As String = SignatureText(cmd.ExecuteScalar())
                    If text Is Nothing Then Return Nothing
                    Return Sha256Hex(text)
                End Using
            End Using
        Catch ex As Exception
            NoteError(ex, "Firma del catalogo non calcolata.")
            Return Nothing
        End Try
    End Function

    ' Testo della firma letto da MySQL: CONCAT_WS di numeri arriva come stringa binaria (byte), che Convert.ToString renderebbe
    ' sempre "System.Byte[]" (firma costante: catalogo cambiato mai visto). Accetta solo 10 numeri separati da due punti, altrimenti Nothing.
    Public Shared Function SignatureText(ByVal raw As Object) As String
        If raw Is Nothing OrElse raw Is DBNull.Value Then Return Nothing
        Dim text As String
        Dim bytes As Byte() = TryCast(raw, Byte())
        If bytes IsNot Nothing Then
            text = Encoding.ASCII.GetString(bytes)
        Else
            text = TryCast(raw, String)
        End If
        If text Is Nothing Then Return Nothing
        Dim parts As String() = text.Split(":"c)
        If parts.Length <> 10 Then Return Nothing
        For Each part As String In parts
            If part.Length = 0 OrElse part.Length > 20 Then Return Nothing
            For Each c As Char In part
                If c < "0"c OrElse c > "9"c Then Return Nothing
            Next
        Next
        Return text
    End Function

    ' Riga pronta valida per la chiave, oppure Nothing (assente, firma diversa, troppo grande, illeggibile, tabella assente, errore).
    Public Shared Function TryRead(ByVal connectionString As String, ByVal readyKey As String) As ReadyResult
        If TablesKnownMissing() Then Return Nothing
        Dim storedSignature As String = Nothing
        Dim json As String = Nothing
        Dim count As Integer = -1
        Try
            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                Using cmd As New MySqlCommand(ReadSql, conn)
                    cmd.CommandTimeout = 5
                    cmd.Parameters.Add("@chiave", MySqlDbType.VarChar).Value = readyKey
                    Using reader As MySqlDataReader = cmd.ExecuteReader()
                        If Not reader.Read() Then Return Nothing
                        storedSignature = Convert.ToString(reader.GetValue(0), CultureInfo.InvariantCulture)
                        count = Convert.ToInt32(reader.GetValue(1), CultureInfo.InvariantCulture)
                        json = Convert.ToString(reader.GetValue(2), CultureInfo.InvariantCulture)
                    End Using
                End Using
            End Using
        Catch ex As Exception
            NoteError(ex, "Lettura dei risultati pronti non riuscita.")
            Return Nothing
        End Try
        If count < 0 OrElse count > MaximumArticles Then Return Nothing
        Dim signature As String = CurrentSignature(connectionString)
        If signature Is Nothing OrElse Not String.Equals(signature, storedSignature, StringComparison.Ordinal) Then Return Nothing
        Dim ids As List(Of Integer) = ParseIds(json)
        If ids Is Nothing OrElse ids.Count <> count Then Return Nothing
        Return New ReadyResult With {.Ids = ids, .Json = json}
    End Function

    ' Primo numero di ogni elemento di [[id,...],[id,...]]; Nothing se il testo non ha la forma attesa (solo cifre, segni, virgole, parentesi).
    Public Shared Function ParseIds(ByVal json As String) As List(Of Integer)
        If json Is Nothing OrElse json.Length < 2 OrElse json(0) <> "["c OrElse json(json.Length - 1) <> "]"c Then Return Nothing
        Dim ids As New List(Of Integer)()
        Dim depth As Integer = 0
        Dim fieldIndex As Integer = 0
        Dim current As New StringBuilder()
        For i As Integer = 0 To json.Length - 1
            Dim c As Char = json(i)
            Select Case c
                Case "["c
                    depth += 1
                    If depth > 2 Then Return Nothing
                    If depth = 2 Then fieldIndex = 0 : current.Length = 0
                Case "]"c, ","c
                    If depth = 2 AndAlso fieldIndex = 0 AndAlso (c = ","c OrElse c = "]"c) AndAlso current.Length > 0 Then
                        Dim id As Integer
                        If Not Integer.TryParse(current.ToString(), NumberStyles.Integer, CultureInfo.InvariantCulture, id) OrElse id <= 0 Then Return Nothing
                        ids.Add(id)
                    End If
                    If depth = 2 Then fieldIndex += 1 : current.Length = 0
                    If c = "]"c Then depth -= 1
                    If depth < 0 Then Return Nothing
                Case "0"c To "9"c, "-"c
                    If depth <> 2 Then Return Nothing
                    current.Append(c)
                Case Else
                    Return Nothing
            End Select
        Next
        If depth <> 0 Then Return Nothing
        Return ids
    End Function

    ' Registro e calcolo dopo una ricerca, in coda. computeRequest Nothing = solo registro. resultCount < 0 = numero non noto.
    Public Shared Sub QueueAfterSearch(ByVal connectionString As String, ByVal aziendaId As Integer, ByVal phrase As String,
                                       ByVal resultCount As Integer, ByVal computeRequest As ComputeRequest)
        If TablesKnownMissing() Then Return
        If Interlocked.Increment(_pendingJobs) > MaximumPendingJobs Then
            Interlocked.Decrement(_pendingJobs)
            LogDropped()
            Return
        End If
        Dim queued As Boolean = False
        Try
            Dim logPhraseValue As String = If(IsLoggablePhrase(phrase), LogPhrase(phrase), Nothing)
            Dim queue As New HostingBackgroundQueue()
            queue.Enqueue(Sub() RunAfterSearch(connectionString, aziendaId, logPhraseValue, resultCount, computeRequest))
            queued = True
        Catch ex As Exception
            NoteError(ex, "Accodamento della ricerca non riuscito.")
        Finally
            If Not queued Then Interlocked.Decrement(_pendingJobs)
        End Try
    End Sub

    Private Shared Sub RunAfterSearch(ByVal connectionString As String, ByVal aziendaId As Integer, ByVal logPhraseValue As String,
                                      ByVal resultCount As Integer, ByVal computeRequest As ComputeRequest)
        Try
            If logPhraseValue IsNot Nothing AndAlso aziendaId > 0 Then WriteLog(connectionString, aziendaId, logPhraseValue, resultCount)
            If computeRequest IsNot Nothing Then
                If Interlocked.CompareExchange(_computing, 1, 0) = 0 Then
                    Try
                        Compute(connectionString, computeRequest)
                    Finally
                        Interlocked.Exchange(_computing, 0)
                    End Try
                End If
            End If
            PruneIfDue(connectionString)
        Catch ex As Exception
            NoteError(ex, "Lavoro della ricerca non riuscito.")
        Finally
            Interlocked.Decrement(_pendingJobs)
        End Try
    End Sub

    Private Shared Sub WriteLog(ByVal connectionString As String, ByVal aziendaId As Integer, ByVal phrase As String, ByVal resultCount As Integer)
        Try
            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                Using cmd As New MySqlCommand(LogSql, conn)
                    cmd.CommandTimeout = 5
                    cmd.Parameters.Add("@azienda", MySqlDbType.Int32).Value = aziendaId
                    cmd.Parameters.Add("@chiave", MySqlDbType.VarChar).Value = Sha256Hex(phrase)
                    cmd.Parameters.Add("@frase", MySqlDbType.VarChar).Value = phrase
                    cmd.Parameters.Add("@risultati", MySqlDbType.Int32).Value = resultCount
                    cmd.ExecuteNonQuery()
                End Using
            End Using
        Catch ex As Exception
            NoteError(ex, "Registro della ricerca non scritto.")
        End Try
    End Sub

    ' Firma letta PRIMA della SELECT: se il catalogo cambia durante il calcolo, la riga nasce gia vecchia e alla lettura si ricalcola.
    Private Shared Sub Compute(ByVal connectionString As String, ByVal request As ComputeRequest)
        Dim signature As String = ComputeSignature(connectionString)
        If signature Is Nothing Then Return
        SyncLock SignatureLock
            _signature = signature
            _signatureTicks = DateTime.UtcNow.Ticks
        End SyncLock
        Try
            Dim json As New StringBuilder()
            Dim count As Integer = 0
            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                Using cmd As New MySqlCommand(request.Sql, conn)
                    cmd.CommandTimeout = 30
                    For Each p As KeyValuePair(Of String, Object) In request.Parameters
                        cmd.Parameters.AddWithValue(p.Key, If(p.Value, DBNull.Value))
                    Next
                    Using reader As MySqlDataReader = cmd.ExecuteReader()
                        json.Append("["c)
                        While reader.Read()
                            count += 1
                            If count > MaximumArticles Then Return
                            If count > 1 Then json.Append(","c)
                            json.Append("["c)
                            For f As Integer = 0 To 5
                                If f > 0 Then json.Append(","c)
                                json.Append(Convert.ToInt64(reader.GetValue(f), CultureInfo.InvariantCulture).ToString(CultureInfo.InvariantCulture))
                            Next
                            json.Append("]"c)
                        End While
                        json.Append("]"c)
                    End Using
                End Using
                Using upsert As New MySqlCommand(UpsertSql, conn)
                    upsert.CommandTimeout = 10
                    upsert.Parameters.Add("@chiave", MySqlDbType.VarChar).Value = request.Key
                    upsert.Parameters.Add("@listino", MySqlDbType.Int32).Value = request.NListino
                    upsert.Parameters.Add("@firma", MySqlDbType.VarChar).Value = signature
                    upsert.Parameters.Add("@articoli", MySqlDbType.Int32).Value = count
                    upsert.Parameters.Add("@risultati", MySqlDbType.MediumText).Value = json.ToString()
                    upsert.ExecuteNonQuery()
                End Using
            End Using
        Catch ex As Exception
            NoteError(ex, "Calcolo dei risultati pronti non riuscito.")
        End Try
    End Sub

    Private Shared Sub PruneIfDue(ByVal connectionString As String)
        Dim nowTicks As Long = DateTime.UtcNow.Ticks
        Dim lastTicks As Long = Interlocked.Read(_lastPruneTicks)
        If nowTicks - lastTicks < TimeSpan.TicksPerHour Then Return
        If Interlocked.CompareExchange(_lastPruneTicks, nowTicks, lastTicks) <> lastTicks Then Return
        Try
            Using conn As New MySqlConnection(connectionString)
                conn.Open()
                For Each sql As String In New String() {PruneReadySql, PruneLogSql}
                    Using cmd As New MySqlCommand(sql, conn)
                        cmd.CommandTimeout = 10
                        cmd.ExecuteNonQuery()
                    End Using
                Next
            End Using
        Catch ex As Exception
            NoteError(ex, "Pulizia delle ricerche non riuscita.")
        End Try
    End Sub

    Private Shared Sub LogDropped()
        Dim nowTicks As Long = DateTime.UtcNow.Ticks
        Dim lastTicks As Long = Interlocked.Read(_lastDropLogTicks)
        If nowTicks - lastTicks < TimeSpan.TicksPerMinute Then Return
        If Interlocked.CompareExchange(_lastDropLogTicks, nowTicks, lastTicks) <> lastTicks Then Return
        Try
            KeepStoreLog.Error("search-ready", "Coda delle ricerche piena: registro o calcolo scartato.", Nothing, Nothing)
        Catch
        End Try
    End Sub
End Class
