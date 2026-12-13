Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Collections.ObjectModel
Imports System.Data
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-FooterSocialLinks.ps1 (SOCIAL-CHANNELS-2A), parte (D): lettura REALE dei profili del piede sul LAB locale con il connettore del sito.
' Verifica l'identita del LAB prima di tutto; utente e segreto arrivano dall'ambiente del processo e non vengono mai stampati.
' Nessun dato reale viene scritto: i casi usano una tabella TEMPORANEA social_buttons, visibile solo a questa sessione, che copre quella vera finche esiste.
' Le due classi qui sotto sostituiscono, solo per la compilazione dell'harness, la cache e il contesto del sito (non usati dalla lettura diretta).
Public NotInheritable Class StorefrontTenantScopedCache
    Public Shared Function GetOrLoad(Of T As Class)(ByVal area As String, ByVal databaseScopeKey As String, ByVal companyId As Integer,
                                                    ByVal extraKey As String, ByVal ttlSeconds As Integer, ByVal loader As Func(Of T)) As T
        Return loader()
    End Function
End Class

Public NotInheritable Class StorefrontSeoTenantContext
    Public Shared Function ConfiguredDatabaseScopeKey() As String
        Return "lab"
    End Function
End Class

Module FooterSocialLabHarness
    Private Const LabUuid As String = "1167ebae-d0c0-11f1-b348-9c7bef540c10"
    Private Const LabSchema As String = "keepstore_regorder_lab_20261025"
    Private total As Integer = 0
    Private failed As Integer = 0

    Private Sub Check(ByVal ok As Boolean, ByVal name As String)
        total += 1
        If Not ok Then
            failed += 1
            Console.WriteLine("FAIL " & name)
        End If
    End Sub

    Private Function Scalar(ByVal connection As MySqlConnection, ByVal sql As String) As Object
        Using command As New MySqlCommand(sql, connection)
            Return command.ExecuteScalar()
        End Using
    End Function

    Private Sub Exec(ByVal connection As MySqlConnection, ByVal sql As String)
        Using command As New MySqlCommand(sql, connection)
            command.ExecuteNonQuery()
        End Using
    End Sub

    Private Function Urls(ByVal links As ReadOnlyCollection(Of KeepStoreFooterSocialLink)) As String
        Dim parts As New List(Of String)()
        If links IsNot Nothing Then
            For Each link As KeepStoreFooterSocialLink In links
                parts.Add(link.Key & "=" & link.Url)
            Next
        End If
        Return String.Join("|", parts)
    End Function

    Function Main() As Integer
        Try
            Dim csb As New MySqlConnectionStringBuilder()
            csb.Server = "127.0.0.1"
            csb.Port = 13317UI
            csb.Database = LabSchema
            csb.UserID = Environment.GetEnvironmentVariable("KS_LAB_USER")
            csb("Password") = Environment.GetEnvironmentVariable("KS_LAB_PWD")
            csb.SslMode = MySqlSslMode.Required
            csb.TlsVersion = "Tls12"
            csb.ConnectionTimeout = 8UI
            csb.DefaultCommandTimeout = 15UI
            csb.Pooling = False
            Using connection As New MySqlConnection(csb.ConnectionString)
                connection.Open()
                Check(Convert.ToString(Scalar(connection, "SELECT @@server_uuid")) = LabUuid AndAlso
                      Convert.ToInt32(Scalar(connection, "SELECT @@port")) = 13317 AndAlso
                      Convert.ToString(Scalar(connection, "SELECT DATABASE()")) = LabSchema, "guardia: identita del LAB")
                If failed > 0 Then
                    Console.WriteLine("FOOTER_SOCIAL_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
                    Return 1
                End If

                ' 1) tabella vera, sola lettura: la query del sito gira sullo schema reale e ogni profilo e un indirizzo https ricostruito
                Dim realCompanies As New List(Of Integer)()
                Using command As New MySqlCommand("SELECT DISTINCT company_id FROM social_buttons ORDER BY company_id", connection)
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            realCompanies.Add(Convert.ToInt32(reader(0)))
                        End While
                    End Using
                End Using
                Check(realCompanies.Count > 0, "tabella vera: almeno un'azienda")
                For Each companyId As Integer In realCompanies
                    Dim real As ReadOnlyCollection(Of KeepStoreFooterSocialLink) = KeepStoreFooterSocial.ReadLinks(connection, companyId)
                    Check(real IsNot Nothing, "tabella vera: lista per l'azienda " & companyId.ToString())
                    If real IsNot Nothing Then
                        For Each link As KeepStoreFooterSocialLink In real
                            Check(link.Url.StartsWith("https://", StringComparison.Ordinal), "tabella vera: indirizzo https")
                        Next
                    End If
                Next

                ' 2) tabella temporanea con la stessa forma: due aziende sintetiche, flag, ordine, valori validi e non validi
                ' stessa forma misurata sul LAB (colonne, tipi, chiave unica azienda+codice)
                Exec(connection, "CREATE TEMPORARY TABLE social_buttons (id INT NOT NULL, company_id INT NOT NULL, social_name VARCHAR(40) NULL, `key` VARCHAR(20) NULL, `value` VARCHAR(255) NULL, " &
                     "enabled TINYINT(1) NOT NULL DEFAULT 0, button_order INT NOT NULL DEFAULT 0, show_widget TINYINT(1) NOT NULL DEFAULT 1, show_footer TINYINT(1) NOT NULL DEFAULT 0, " &
                     "show_product TINYINT(1) NOT NULL DEFAULT 0, label_text VARCHAR(60) NULL, PRIMARY KEY (id), UNIQUE KEY uq_tmp_company_key (company_id, `key`))")
                Try
                    Exec(connection, "INSERT INTO social_buttons (id, company_id, social_name, `key`, `value`, enabled, button_order, show_widget, show_footer, show_product) VALUES " &
                         "(901, 7, 'Instagram', 'instagram', 'https://www.instagram.com/alfa.srl/', 1, 5, 0, 1, 0)," &
                         "(902, 7, 'TikTok', 'tiktok', '@alfa', 1, 1, 0, 0, 0)," &
                         "(903, 7, 'Messenger', 'facebook', '123456789', 0, 1, 1, 1, 0)," &
                         "(904, 7, 'YouTube', 'youtube', 'https://www.youtube.com/@alfacanale', 1, 2, 0, 1, 0)," &
                         "(905, 7, 'Custom link', 'link', 'https://evil.example/x', 1, 0, 0, 1, 0)," &
                         "(906, 7, 'X', 'x', 'https://evil.example/alfa', 1, 0, 0, 1, 0)," &
                         "(907, 8, 'Instagram', 'instagram', 'beta.spa', 1, 0, 0, 1, 0)")
                    Check(Urls(KeepStoreFooterSocial.ReadLinks(connection, 7)) = "youtube=https://www.youtube.com/@alfacanale|instagram=https://www.instagram.com/alfa.srl",
                          "temporanea: azienda 7 solo abilitati+piede, ordine, indirizzi ricostruiti, link e host estranei scartati")
                    Check(Urls(KeepStoreFooterSocial.ReadLinks(connection, 8)) = "instagram=https://www.instagram.com/beta.spa", "temporanea: azienda 8 solo i suoi profili")
                    Check(KeepStoreFooterSocial.ReadLinks(connection, 9).Count = 0, "temporanea: azienda senza righe = lista vuota")
                Finally
                    Exec(connection, "DROP TEMPORARY TABLE IF EXISTS social_buttons")
                End Try

                ' 3) database non ancora allineato (colonne nuove assenti, errore 1054): lista vuota, nessun errore
                Exec(connection, "CREATE TEMPORARY TABLE social_buttons (id INT NOT NULL, company_id INT NOT NULL, social_name VARCHAR(40) NULL, `key` VARCHAR(20) NULL, `value` VARCHAR(255) NULL, enabled TINYINT(1) NOT NULL DEFAULT 0, button_order INT NOT NULL DEFAULT 0)")
                Try
                    Exec(connection, "INSERT INTO social_buttons (id, company_id, social_name, `key`, `value`, enabled, button_order) VALUES (1, 7, 'Instagram', 'instagram', 'alfa', 1, 0)")
                    Dim oldSchema As ReadOnlyCollection(Of KeepStoreFooterSocialLink) = Nothing
                    Dim threw As Boolean = False
                    Try
                        oldSchema = KeepStoreFooterSocial.ReadLinks(connection, 7)
                    Catch
                        threw = True
                    End Try
                    Check(Not threw AndAlso oldSchema IsNot Nothing AndAlso oldSchema.Count = 0, "schema vecchio (1054): lista vuota senza errore")
                Finally
                    Exec(connection, "DROP TEMPORARY TABLE IF EXISTS social_buttons")
                End Try
                Check(Convert.ToInt64(Scalar(connection, "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='social_buttons' AND COLUMN_NAME='show_footer'")) = 1,
                      "dopo la prova la tabella vera e intatta (ha ancora show_footer)")
            End Using
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & ": " & ex.Message)
            failed += 1
        End Try
        Console.WriteLine("FOOTER_SOCIAL_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function
End Module
