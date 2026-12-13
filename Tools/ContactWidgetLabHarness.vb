Option Strict On
Option Explicit On

Imports System
Imports System.Collections.Generic
Imports System.Data
Imports MySql.Data.MySqlClient

' Harness di Tools/Test-ContactWidget.ps1 (SOCIAL-CHANNELS-2B), parte (D): lettura REALE dei canali di contatto sul LAB locale con il connettore del sito.
' Verifica l'identita del LAB prima di tutto; utente e segreto arrivano dall'ambiente del processo e non vengono mai stampati.
' Nessun dato reale viene scritto: i casi usano tabelle TEMPORANEE social_buttons e social_buttons_rules, visibili solo a questa sessione,
' che coprono quelle vere finche esistono. Le due classi qui sotto sostituiscono, solo per la compilazione, la cache e il contesto del sito.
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

Module ContactWidgetLabHarness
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

    Private Function Describe(ByVal model As KeepStoreContactModel) As String
        Dim parts As New List(Of String)()
        For Each item As KeepStoreContactItem In model.WidgetItems
            parts.Add(item.Key & "=" & item.Target)
        Next
        Return "W:" & String.Join(",", parts) & " P:" & If(model.ProductChannel Is Nothing, "-", model.ProductChannel.Key & "=" & model.ProductChannel.Target) &
               " C:" & model.CallToAction & " S:" & model.Position & " K:" & model.ButtonColor & " H:" & model.OpeningHours & " V:" & If(model.ShowOnMobile, "1", "0") & If(model.ShowOnDesktop, "1", "0")
    End Function

    Private Const NewButtons As String =
        "CREATE TEMPORARY TABLE social_buttons (id INT NOT NULL, company_id INT NOT NULL, social_name VARCHAR(40) NULL, `key` VARCHAR(20) NULL, `value` VARCHAR(255) NULL, " &
        "enabled TINYINT(1) NOT NULL DEFAULT 0, button_order INT NOT NULL DEFAULT 0, show_widget TINYINT(1) NOT NULL DEFAULT 1, show_footer TINYINT(1) NOT NULL DEFAULT 0, " &
        "show_product TINYINT(1) NOT NULL DEFAULT 0, label_text VARCHAR(60) NULL, PRIMARY KEY (id))"
    Private Const NewRules As String =
        "CREATE TEMPORARY TABLE social_buttons_rules (id INT NOT NULL, company_id INT NOT NULL, enabled TINYINT(1) NOT NULL DEFAULT 0, callToAction VARCHAR(256) NULL, " &
        "buttonColor VARCHAR(7) NULL, position VARCHAR(5) NULL, welcomeMessage VARCHAR(255) NULL, openingHours VARCHAR(120) NULL, showOnMobile TINYINT(1) NOT NULL DEFAULT 1, " &
        "showOnDesktop TINYINT(1) NOT NULL DEFAULT 1, PRIMARY KEY (id))"

    Private Sub DropTemporary(ByVal connection As MySqlConnection)
        Exec(connection, "DROP TEMPORARY TABLE IF EXISTS social_buttons")
        Exec(connection, "DROP TEMPORARY TABLE IF EXISTS social_buttons_rules")
    End Sub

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
                    Console.WriteLine("CONTACT_WIDGET_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
                    Return 1
                End If

                ' 1) tabelle vere, sola lettura: le query del sito girano sullo schema reale, ogni voce e un canale ammesso
                Dim realCompanies As New List(Of Integer)()
                Using command As New MySqlCommand("SELECT DISTINCT company_id FROM social_buttons ORDER BY company_id", connection)
                    Using reader As MySqlDataReader = command.ExecuteReader()
                        While reader.Read()
                            realCompanies.Add(Convert.ToInt32(reader(0)))
                        End While
                    End Using
                End Using
                Check(realCompanies.Count > 0, "tabelle vere: almeno un'azienda")
                For Each companyId As Integer In realCompanies
                    Dim real As KeepStoreContactModel = KeepStoreContactWidget.ReadModel(connection, companyId)
                    Check(real IsNot Nothing, "tabelle vere: modello per l'azienda " & companyId.ToString())
                    If real IsNot Nothing Then
                        For Each item As KeepStoreContactItem In real.WidgetItems
                            Check(Array.IndexOf(KeepStoreContactWidgetPolicy.WidgetChannelKeys(), item.Key) >= 0 AndAlso item.Target <> "", "tabelle vere: canale ammesso e valido")
                        Next
                    End If
                Next

                ' 2) tabelle temporanee con lo schema nuovo: due aziende, spunte Pulsante/Scheda, ordine, regola, valori non validi
                Exec(connection, NewButtons)
                Exec(connection, NewRules)
                Try
                    Exec(connection, "INSERT INTO social_buttons (id, company_id, social_name, `key`, `value`, enabled, button_order, show_widget, show_footer, show_product, label_text) VALUES " &
                         "(901, 7, 'WhatsApp', 'whatsapp', '+39 333 1234567', 1, 2, 1, 0, 1, NULL)," &
                         "(902, 7, 'Telegram', 'telegram', 'https://t.me/alfa_srl', 1, 1, 1, 1, 0, 'Telegram assistenza')," &
                         "(903, 7, 'Email', 'email', 'info@alfa.it', 1, 3, 0, 0, 1, NULL)," &
                         "(904, 7, 'Instagram', 'instagram', 'alfa', 1, 0, 1, 1, 0, NULL)," &
                         "(905, 7, 'Call', 'call', 'ufficio', 1, 4, 1, 0, 0, NULL)," &
                         "(906, 7, 'Messenger', 'facebook', 'alfa.srl', 0, 0, 1, 0, 0, NULL)," &
                         "(911, 8, 'Email', 'email', 'beta@beta.it', 1, 0, 1, 0, 1, NULL)," &
                         "(912, 8, 'WhatsApp', 'whatsapp', '393330000001', 1, 1, 1, 0, 0, NULL)," &
                         "(913, 8, 'WhatsApp 2', 'whatsapp', '393330000002', 1, 2, 1, 0, 0, NULL)")
                    Exec(connection, "INSERT INTO social_buttons_rules (id, company_id, enabled, callToAction, buttonColor, position, welcomeMessage, openingHours, showOnMobile, showOnDesktop) VALUES " &
                         "(1, 7, 1, 'Scrivici', '#E74339', 'left', 'Ciao', 'Lun-Ven 9-18', 1, 0)," &
                         "(2, 8, 0, NULL, NULL, NULL, NULL, NULL, 1, 1)")
                    Check(Describe(KeepStoreContactWidget.ReadModel(connection, 7)) = "W:telegram=alfa_srl,whatsapp=393331234567 P:whatsapp=393331234567 C:Scrivici S:left K:#E74339 H:Lun-Ven 9-18 V:10",
                          "temporanee: azienda 7 pulsante e scheda dalle spunte, ordine, regola letta (" & Describe(KeepStoreContactWidget.ReadModel(connection, 7)) & ")")
                    Check(Describe(KeepStoreContactWidget.ReadModel(connection, 8)) = "W: P:email=beta@beta.it C: S:right K: H: V:11",
                          "temporanee: azienda 8 regola spenta = niente pulsante, scheda e-mail, WhatsApp doppio escluso (" & Describe(KeepStoreContactWidget.ReadModel(connection, 8)) & ")")
                    Check(Describe(KeepStoreContactWidget.ReadModel(connection, 9)) = Describe(KeepStoreContactModel.None), "temporanee: azienda senza righe = nessun canale")
                    Exec(connection, "INSERT INTO social_buttons_rules (id, company_id, enabled, callToAction, buttonColor, position, welcomeMessage, openingHours, showOnMobile, showOnDesktop) VALUES (3, 7, 1, 'Altra', NULL, 'right', NULL, NULL, 1, 1)")
                    Check(Describe(KeepStoreContactWidget.ReadModel(connection, 7)).StartsWith("W: P:whatsapp=393331234567 ", StringComparison.Ordinal), "temporanee: due regole per la stessa azienda = pulsante spento, scheda intatta")
                Finally
                    DropTemporary(connection)
                End Try

                ' 3) database non ancora allineato (colonne nuove assenti, errore 1054): la lettura di oggi, solo WhatsApp
                Exec(connection, "CREATE TEMPORARY TABLE social_buttons (id INT NOT NULL, company_id INT NOT NULL, social_name VARCHAR(40) NULL, `key` VARCHAR(20) NULL, `value` VARCHAR(255) NULL, enabled TINYINT(1) NOT NULL DEFAULT 0, button_order INT NOT NULL DEFAULT 0, PRIMARY KEY (id))")
                Exec(connection, "CREATE TEMPORARY TABLE social_buttons_rules (id INT NOT NULL, company_id INT NOT NULL, enabled TINYINT(1) NOT NULL DEFAULT 0, callToAction VARCHAR(256) NULL, position VARCHAR(5) NULL, PRIMARY KEY (id))")
                Try
                    Exec(connection, "INSERT INTO social_buttons (id, company_id, social_name, `key`, `value`, enabled, button_order) VALUES (1, 7, 'WhatsApp', 'whatsapp', '393331234567', 1, 0), (2, 7, 'Telegram', 'telegram', 'alfa_srl', 1, 1)")
                    Exec(connection, "INSERT INTO social_buttons_rules (id, company_id, enabled, callToAction, position) VALUES (1, 7, 1, 'Chatta', 'left')")
                    Dim oldModel As KeepStoreContactModel = Nothing
                    Dim threw As Boolean = False
                    Try
                        oldModel = KeepStoreContactWidget.ReadModel(connection, 7)
                    Catch
                        threw = True
                    End Try
                    Check(Not threw AndAlso oldModel IsNot Nothing AndAlso Describe(oldModel) = "W:whatsapp=393331234567 P:whatsapp=393331234567 C:Chatta S:left K: H: V:11",
                          "schema vecchio (1054): pulsante e scheda WhatsApp come oggi, senza errore")
                Finally
                    DropTemporary(connection)
                End Try
                Check(Convert.ToInt64(Scalar(connection, "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='social_buttons_rules' AND COLUMN_NAME='showOnDesktop'")) = 1 AndAlso
                      Convert.ToInt64(Scalar(connection, "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='social_buttons' AND COLUMN_NAME='show_product'")) = 1,
                      "dopo la prova le tabelle vere sono intatte")
            End Using
        Catch ex As Exception
            Console.WriteLine("HARNESS_ERROR " & ex.GetType().Name & ": " & ex.Message)
            failed += 1
        End Try
        Console.WriteLine("CONTACT_WIDGET_LAB CHECKS=" & total.ToString() & " FAIL=" & failed.ToString())
        Return If(failed = 0, 0, 1)
    End Function
End Module
