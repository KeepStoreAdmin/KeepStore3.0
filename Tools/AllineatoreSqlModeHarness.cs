// GESTIONALE-ALLINEATORE-SQLMODE-1A e GESTIONALE-ALLINEATORE-TRIGGER-1A. Banco di prova del programma di allineamento dei database (MySqlSchemaAligner,
// repository del gestionale). Si compila INSIEME ai file veri Models/*.cs e Services/*.cs del programma (li passa
// Tools/Test-AllineatoreSqlMode.ps1) e usa solo le loro classi pubbliche: lettura dello schema, confronto, generazione
// dello script, esecuzione, riconfronto. Gira SOLO sul LAB e solo su oggetti di prova col prefisso ks_al_, che crea
// e cancella da se; alla fine l'impronta del LAB deve essere identica a quella di partenza.
// "Sorgente" e "destinazione" sono due letture dello stesso schema in due momenti: prima gli oggetti di prova sono
// creati come li ha la sorgente (alcuni in modo SQL rigoroso), poi sono rimessi come li avrebbe una destinazione
// allineata dal programma di oggi (tutti non rigorosi, alcuni con testo diverso).
// La parte T prova i trigger: piu trigger sullo stesso evento della stessa tabella devono restare nell'ordine di
// esecuzione della sorgente, e un trigger col solo modo SQL diverso deve essere riallineato. Lo script e generato con
// gli oggetti nell'ordine in cui li passa la maschera (per tipo e poi per nome), non in quello del confronto.
// Ambiente: KS_LAB_USER, KS_LAB_PWD, KS_LAB_DB (la credenziale arriva solo dall'ambiente del processo). Solo ASCII.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using MySql.Data.MySqlClient;
using MySqlSchemaAligner.Models;
using MySqlSchemaAligner.Services;

internal static class AllineatoreSqlModeHarness
{
    private const string LabUuid = "1167ebae-d0c0-11f1-b348-9c7bef540c10";
    private const string LabDb = "keepstore_regorder_lab_20261025";
    private const string LabHost = "127.0.0.1";
    private const int LabPort = 13317;
    private const string Strict = "STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION";
    private const string Lax = "NO_AUTO_VALUE_ON_ZERO";
    private const string Ansi = "ANSI_QUOTES,STRICT_TRANS_TABLES";
    private const string Prefix = "ks_al_";

    private static readonly Regex SetMode =
        new Regex(@"^\s*SET\s+SESSION\s+sql_mode\s*=\s*'([^']*)'\s*;\s*$", RegexOptions.IgnoreCase);

    private static MySqlConnection _conn;
    private static int _ok, _fail;

    private static int Main()
    {
        string user = Environment.GetEnvironmentVariable("KS_LAB_USER");
        string labKey = Environment.GetEnvironmentVariable("KS_LAB_PWD");
        string db = Environment.GetEnvironmentVariable("KS_LAB_DB");
        if (string.IsNullOrEmpty(user) || string.IsNullOrEmpty(labKey) || db != LabDb)
        {
            Console.WriteLine("HARNESS_ERROR ambiente del LAB assente o database non previsto");
            return 2;
        }

        string before = null;
        try
        {
            var csb = new MySqlConnectionStringBuilder
            {
                Server = LabHost, Port = (uint)LabPort, UserID = user, Database = db,
                SslMode = MySqlSslMode.Required, Pooling = false, AllowUserVariables = true, CharacterSet = "utf8mb4"
            };
            csb["Password"] = labKey;
            _conn = new MySqlConnection(csb.ConnectionString);
            _conn.Open();

            // identita del LAB prima di qualunque scrittura
            string ident = Scalar("SELECT CONCAT(@@server_uuid, '|', @@port, '|', DATABASE())");
            if (ident != LabUuid + "|" + LabPort + "|" + LabDb)
            {
                Console.WriteLine("HARNESS_ERROR istanza non riconosciuta come LAB: nessuna scrittura");
                return 2;
            }

            Console.WriteLine("INFO oggetti_di_prova_trovati_prima_della_pulizia=" + Scalar(
                "SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME LIKE 'ks\\_al\\_%') + " +
                "(SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'ks\\_al\\_%') + " +
                "(SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'ks\\_al\\_%')"));
            DropScratch();
            before = Fingerprint();

            var service = new MySqlMetadataService(LabHost, LabPort, user, labKey);
            var definer = new MySqlUser { User = user, Host = LabHost };

            // ---- stato "sorgente"
            Exec("CREATE TABLE ks_al_t (id INT NOT NULL PRIMARY KEY, v VARCHAR(5) NOT NULL, n INT NOT NULL DEFAULT 0)");
            Create(Strict, "CREATE PROCEDURE ks_al_p1(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (1, p); END");
            Create(Strict, "CREATE PROCEDURE ks_al_p2(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (2, p); END");
            Create(Lax, "CREATE PROCEDURE ks_al_p3(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (3, p); END");
            Create(Strict, "CREATE PROCEDURE ks_al_p4(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (4, p); END");
            Create(Ansi, "CREATE PROCEDURE ks_al_p5(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (\"id\", \"v\") VALUES (5, p); END");
            Create("TRADITIONAL", "CREATE PROCEDURE ks_al_p7(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (7, p); END");
            string trad = ModeOf("ROUTINES", "ROUTINE", "ks_al_p7");
            Create("", "CREATE PROCEDURE ks_al_p6(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (6, p); END");
            Create(Strict, "CREATE FUNCTION ks_al_f1(p VARCHAR(50)) RETURNS INT DETERMINISTIC NO SQL RETURN CHAR_LENGTH(p)");
            Create(Strict, "CREATE EVENT ks_al_ev1 ON SCHEDULE EVERY 1 YEAR STARTS '2099-01-01 00:00:00' DISABLE DO DELETE FROM ks_al_t WHERE id = -1");
            Create(Strict, "CREATE TRIGGER ks_al_t1 BEFORE INSERT ON ks_al_t FOR EACH ROW SET NEW.n = 1");
            Create(Strict, "CREATE TRIGGER ks_al_t2 BEFORE UPDATE ON ks_al_t FOR EACH ROW SET NEW.n = 2");
            Create(Lax, "CREATE VIEW ks_al_v1 AS SELECT id, v FROM ks_al_t");
            DatabaseSchema src = service.LoadSchema(db);

            // ---- stato "destinazione": come la lascerebbe il programma di oggi (tutto non rigoroso), piu testi diversi
            Exec("DROP PROCEDURE ks_al_p1");
            Create(Lax, "CREATE PROCEDURE ks_al_p1(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (1, p); END");
            Exec("DROP PROCEDURE ks_al_p2");
            Create(Lax, "CREATE PROCEDURE ks_al_p2(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (22, p); END");
            Exec("DROP PROCEDURE ks_al_p4");
            Exec("DROP PROCEDURE ks_al_p5");
            Create(Lax, "CREATE PROCEDURE ks_al_p5(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (55, p); END");
            Exec("DROP PROCEDURE ks_al_p6");
            Create(Lax, "CREATE PROCEDURE ks_al_p6(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (6, p); END");
            Create(Lax, "CREATE PROCEDURE ks_al_px() BEGIN DELETE FROM ks_al_t WHERE id = -2; END");
            Exec("DROP PROCEDURE ks_al_p7");
            Create(Lax, "CREATE PROCEDURE ks_al_p7(IN p VARCHAR(50)) BEGIN INSERT INTO ks_al_t (id, v) VALUES (7, p); END");
            Exec("DROP FUNCTION ks_al_f1");
            Create(Lax, "CREATE FUNCTION ks_al_f1(p VARCHAR(50)) RETURNS INT DETERMINISTIC NO SQL RETURN CHAR_LENGTH(p)");
            Exec("DROP EVENT ks_al_ev1");
            Create(Lax, "CREATE EVENT ks_al_ev1 ON SCHEDULE EVERY 1 YEAR STARTS '2099-01-01 00:00:00' DISABLE DO DELETE FROM ks_al_t WHERE id = -1");
            Exec("DROP TRIGGER ks_al_t1");
            Create(Lax, "CREATE TRIGGER ks_al_t1 BEFORE INSERT ON ks_al_t FOR EACH ROW SET NEW.n = 9");
            Exec("DROP TRIGGER ks_al_t2");
            Create(Lax, "CREATE TRIGGER ks_al_t2 BEFORE UPDATE ON ks_al_t FOR EACH ROW SET NEW.n = 2");
            Exec("DROP VIEW ks_al_v1");
            Create(Lax, "CREATE VIEW ks_al_v1 AS SELECT id FROM ks_al_t");
            DatabaseSchema dst = service.LoadSchema(db);

            // ---- A. confronto e istruzioni generate
            List<DiffItem> all = new SchemaComparer(definer).Compare(src, dst);
            List<DiffItem> diffs = all.Where(d => d.Name.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase)).ToList();
            Console.WriteLine("INFO altre_differenze_fuori_prova=" + all.Count(d => d.HasChanges && !d.Name.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase)));

            DiffItem p1 = Find(diffs, ObjectKind.Procedure, "ks_al_p1");
            Check("A01", p1 != null && p1.Status == DiffStatus.Different, "procedura con stesso testo e modo diverso: Differente");
            Check("A02", p1 != null && p1.Details.Any(x => x.IndexOf("sql_mode", StringComparison.OrdinalIgnoreCase) >= 0), "il dettaglio dice che cambia il sql_mode");
            Check("A03", SetBeforeDrop(p1, Strict), "p1: SET del modo della sorgente davanti al DROP");
            DiffItem p2 = Find(diffs, ObjectKind.Procedure, "ks_al_p2");
            Check("A04", p2 != null && p2.Status == DiffStatus.Different && SetBeforeDrop(p2, Strict), "procedura con testo diverso: ricreata col modo della sorgente");
            DiffItem p3 = Find(diffs, ObjectKind.Procedure, "ks_al_p3");
            Check("A05", p3 != null && p3.Status == DiffStatus.Identical && !p3.HasChanges, "procedura uguale in testo e modo: Identica");
            DiffItem p4 = Find(diffs, ObjectKind.Procedure, "ks_al_p4");
            Check("A06", p4 != null && p4.Status == DiffStatus.MissingInTarget && SetBeforeDrop(p4, Strict), "procedura mancante: creata col modo della sorgente");
            DiffItem px = Find(diffs, ObjectKind.Procedure, "ks_al_px");
            Check("A07", px != null && px.Status == DiffStatus.ExtraInTarget && px.ApplyStatements.Count == 0 && px.DestructiveStatements.Count == 1, "procedura solo in destinazione: un solo DROP");
            DiffItem f1 = Find(diffs, ObjectKind.Function, "ks_al_f1");
            Check("A08", f1 != null && f1.Status == DiffStatus.Different && SetBeforeDrop(f1, Strict), "funzione con solo modo diverso: Differente, col modo della sorgente");
            DiffItem ev1 = Find(diffs, ObjectKind.Event, "ks_al_ev1");
            Check("A09", ev1 != null && ev1.Status == DiffStatus.Different && SetBeforeDrop(ev1, Strict), "evento con solo modo diverso: Differente, col modo della sorgente");
            DiffItem t1 = Find(diffs, ObjectKind.Trigger, "ks_al_t1");
            Check("A10", t1 != null && t1.Status == DiffStatus.Different && SetBeforeDrop(t1, Strict), "trigger con testo diverso: ricreato col modo della sorgente");
            DiffItem t2 = Find(diffs, ObjectKind.Trigger, "ks_al_t2");
            Check("A11", t2 != null && t2.Status == DiffStatus.Different && SetBeforeDrop(t2, Strict), "trigger con solo modo diverso: Differente, ricreato col modo della sorgente");
            DiffItem v1 = Find(diffs, ObjectKind.View, "ks_al_v1");
            Check("A12", v1 != null && v1.Status == DiffStatus.Different && !v1.ApplyStatements.Any(x => SetMode.IsMatch(x)), "vista: nessun SET di sql_mode");
            DiffItem p5 = Find(diffs, ObjectKind.Procedure, "ks_al_p5");
            Check("A14", p5 != null && p5.Status == DiffStatus.Different && SetBeforeDrop(p5, Ansi), "procedura scritta con le virgolette ANSI: ricreata col suo modo");
            DiffItem p6 = Find(diffs, ObjectKind.Procedure, "ks_al_p6");
            Check("A15", p6 != null && p6.Status == DiffStatus.Different && SetBeforeDrop(p6, ""), "procedura con modo vuoto in sorgente: Differente, SET col modo vuoto");
            DiffItem p7 = Find(diffs, ObjectKind.Procedure, "ks_al_p7");
            Check("A16", trad != null && trad.Contains("STRICT_ALL_TABLES") && p7 != null && p7.Status == DiffStatus.Different && SetBeforeDrop(p7, trad), "procedura creata con un modo composto (TRADITIONAL): SET col modo esteso letto dalla sorgente");
            Check("A13", new[] { p1, p2, p4, p5, p6, p7, f1, ev1, t1 }.All(RestoresScriptMode), "dopo ogni oggetto ricreato la sessione torna al modo dello script");

            // ---- B. esecuzione dello script e stato finale
            // prima una selezione parziale (solo p1): le istruzioni di un oggetto devono bastare a se stesse
            ScriptExecutionResult partial = service.ExecuteScript(
                new AlignmentScriptGenerator().Generate(db, db, definer, diffs.Where(x => x == p1).ToList(), false));
            Check("B00", partial.Success && SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p1"), Strict) && SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p2"), Lax),
                "selezione del solo p1: p1 diventa rigorosa, p2 non viene toccata");
            string script = new AlignmentScriptGenerator().Generate(db, db, definer, diffs, false);
            ScriptExecutionResult run = service.ExecuteScript(script);
            Check("B01", run.Success, "lo script generato si esegue senza errori" + (run.Success ? "" : ": " + Short(run.ErrorMessage)));
            Check("B02", SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p1"), Strict), "p1 e rigorosa dopo l'allineamento");
            Check("B03", SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p2"), Strict), "p2 e rigorosa dopo l'allineamento");
            Check("B04", SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p3"), Lax), "p3 resta non rigorosa");
            Check("B05", SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p4"), Strict), "p4 creata rigorosa");
            Check("B06", SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_f1"), Strict), "f1 e rigorosa dopo l'allineamento");
            Check("B07", SameMode(ModeOf("EVENTS", "EVENT", "ks_al_ev1"), Strict), "ev1 e rigoroso dopo l'allineamento");
            Check("B08", Scalar("SELECT STATUS FROM information_schema.EVENTS WHERE EVENT_SCHEMA = DATABASE() AND EVENT_NAME = 'ks_al_ev1'") == "DISABLED", "ev1 resta disattivato");
            Check("B09", SameMode(ModeOf("TRIGGERS", "TRIGGER", "ks_al_t1"), Strict), "t1 e rigoroso dopo l'allineamento");
            Check("B18", SameMode(ModeOf("TRIGGERS", "TRIGGER", "ks_al_t2"), Strict), "t2 (solo modo diverso) e rigoroso dopo l'allineamento");
            Check("B10", Scalar("SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ks_al_px'") == "0", "px cancellata");

            // comportamento: sessione non rigorosa, valore piu lungo della colonna. Routine rigorosa = errore 1265 (o 1406), nessuna riga.
            Exec("SET SESSION sql_mode = '" + Lax + "'");
            int err = ErrorOf("CALL ks_al_p1('troppo lungo')");
            Check("B11", (err == 1265 || err == 1406) && Scalar("SELECT COUNT(*) FROM ks_al_t WHERE id = 1") == "0", "p1 rifiuta il valore troppo lungo (errore " + err + ") invece di tagliarlo");
            err = ErrorOf("CALL ks_al_p3('troppo lungo')");
            Check("B12", err == 0 && Scalar("SELECT CONCAT(v, '|', n) FROM ks_al_t WHERE id = 3") == "tropp|1", "p3 non rigorosa taglia come prima; il trigger t1 ha il testo della sorgente");

            Check("B14", SameMode(ModeOf("ROUTINES", "ROUTINE", "ks_al_p5"), Ansi), "p5 ricreata col modo delle virgolette ANSI");
            err = ErrorOf("CALL ks_al_p5('abc')");
            Check("B15", err == 0 && Scalar("SELECT v FROM ks_al_t WHERE id = 5") == "abc", "p5 funziona dopo l'allineamento (errore " + err + ")");
            string m6 = ModeOf("ROUTINES", "ROUTINE", "ks_al_p6");
            Check("B16", m6 != null && m6.Length == 0, "p6 ha il modo vuoto come in sorgente");
            Check("B17", trad != null && ModeOf("ROUTINES", "ROUTINE", "ks_al_p7") == trad, "p7 ha lo stesso modo composto della sorgente");

            // riconfronto come fa il programma dopo l'esecuzione
            DatabaseSchema dst2 = service.LoadSchema(db);
            List<DiffItem> again = new SchemaComparer(definer).Compare(src, dst2)
                .Where(d => d.Name.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase) && d.HasChanges).ToList();
            Check("B13", again.Count == 0, "il riconfronto non trova piu differenze" + (again.Count == 0 ? "" : ": " + string.Join(",", again.Select(d => d.Name))));

            // ---- C. uno script che si ferma a meta di un oggetto non deve lasciare il suo modo alla lettura successiva
            ScriptExecutionResult broken = service.ExecuteScript(
                "USE `" + db + "`;\nSET SESSION sql_mode = 'ANSI_QUOTES';\nDROP PROCEDURE ks_al_non_esiste;\n");
            Check("C01", !broken.Success, "lo script con un errore risulta fallito");
            bool leaked = false;
            for (int i = 0; i < 3 && !leaked; i++)
            {
                RoutineObject view;
                DatabaseSchema reread = service.LoadSchema(db);
                leaked = !reread.Views.TryGetValue("ks_al_v1", out view) || view.CreateStatement == null ||
                         view.CreateStatement.IndexOf('`') < 0 || view.CreateStatement.IndexOf('"') >= 0;
            }
            Check("C02", !leaked, "dopo uno script interrotto la lettura dello schema non eredita il modo SQL della sessione interrotta");

            Triggers(service, definer, db);
            Unit();
        }
        catch (Exception ex)
        {
            _fail++;
            Console.WriteLine("HARNESS_ERROR " + ex.GetType().Name + ": " + Short(ex.Message));
        }
        finally
        {
            try
            {
                if (_conn != null && _conn.State == System.Data.ConnectionState.Open && before != null)
                {
                    DropScratch();
                    string after = Fingerprint();
                    Check("Z01", after == before, "LAB identico alla partenza" + (after == before ? "" : " - oggetti diversi: " + Differences(before, after)));
                }
            }
            catch (Exception ex)
            {
                _fail++;
                Console.WriteLine("HARNESS_ERROR pulizia: " + Short(ex.Message));
            }
            if (_conn != null) _conn.Dispose();
        }

        Console.WriteLine("ALLINEATORE_SQLMODE_HARNESS OK=" + _ok + " FAIL=" + _fail);
        return _fail == 0 ? 0 : 1;
    }


    // ------------------------------------------------------------------ T. ordine e modo dei trigger

    /// <summary>Gli oggetti da allineare nell'ordine in cui li passa la maschera: per tipo, poi per nome.</summary>
    private static List<DiffItem> UiOrder(IEnumerable<DiffItem> items)
    {
        return items.Where(d => d.HasChanges).GroupBy(d => d.Kind).OrderBy(g => (int)g.Key)
            .SelectMany(g => g.OrderBy(i => i.Name, StringComparer.OrdinalIgnoreCase)).ToList();
    }

    private static void Trg(string mode, string name, string when, string body, string table = "ks_al_g")
    {
        Create(mode, "CREATE TRIGGER " + name + " " + when + " ON " + table + " FOR EACH ROW " + body);
    }

    private const string Long4b = "4b345678901234567890XXXXX";

    private static string Add(string letter) { return "SET NEW.s = CONCAT(NEW.s, '" + letter + "')"; }
    private static string Log(string text) { return "INSERT INTO ks_al_log (t) VALUES ('" + text + "')"; }

    private static string OrderOf(string timing, string manipulation, string table = "ks_al_g")
    {
        return Scalar("SELECT GROUP_CONCAT(TRIGGER_NAME ORDER BY ACTION_ORDER SEPARATOR ',') FROM information_schema.TRIGGERS " +
                      "WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = '" + table + "' AND ACTION_TIMING = '" + timing +
                      "' AND EVENT_MANIPULATION = '" + manipulation + "'");
    }

    private static string LogText()
    {
        string v = Scalar("SELECT GROUP_CONCAT(t ORDER BY seq SEPARATOR ',') FROM ks_al_log");
        Exec("DELETE FROM ks_al_log");
        return v ?? "";
    }

    private static void DropTriggersOnG()
    {
        foreach (string n in Names("SELECT TRIGGER_NAME FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE IN ('ks_al_g', 'ks_al_h')"))
            Exec("DROP TRIGGER `" + n + "`");
    }

    private static void Triggers(MySqlMetadataService service, MySqlUser definer, string db)
    {
        Exec("SET SESSION sql_mode = '" + Lax + "'");
        Exec("CREATE TABLE ks_al_g (id INT NOT NULL PRIMARY KEY, s VARCHAR(40) NOT NULL DEFAULT '')");
        Exec("CREATE TABLE ks_al_h (id INT NOT NULL PRIMARY KEY, s VARCHAR(40) NOT NULL DEFAULT '')");
        Exec("CREATE TABLE ks_al_log (seq INT NOT NULL AUTO_INCREMENT PRIMARY KEY, t VARCHAR(20) NOT NULL)");

        // ---- sorgente: i nomi sono scelti perche l'ordine alfabetico sia diverso dall'ordine di esecuzione
        Trg(Lax, "ks_al_g1_z", "BEFORE INSERT", Add("1"));
        Trg(Lax, "ks_al_g1_m", "BEFORE INSERT", Add("2"));
        Trg(Lax, "ks_al_g1_a", "BEFORE INSERT", Add("3"));
        Trg(Lax, "ks_al_g2_b", "BEFORE UPDATE", Add("1"));
        Trg(Lax, "ks_al_g2_a", "BEFORE UPDATE", Add("2"));
        Trg(Lax, "ks_al_g3_c", "AFTER INSERT", Log("3c"));
        Trg(Lax, "ks_al_g3_b", "AFTER INSERT", Log("3b"));
        Trg(Lax, "ks_al_g3_a", "AFTER INSERT", Log("3a"));
        // gruppo 4, su un'altra tabella: il primo e rigoroso e scrive un testo piu lungo della colonna del registro (20)
        Trg(Strict, "ks_al_g4_b", "AFTER UPDATE", Log(Long4b), "ks_al_h");
        Trg(Lax, "ks_al_g4_a", "AFTER UPDATE", Log("4a"), "ks_al_h");
        Trg(Lax, "ks_al_g5_b", "AFTER DELETE", Log("5b"));
        Trg(Lax, "ks_al_g5_a", "AFTER DELETE", Log("5a"));
        Trg(Lax, "ks_al_g6_c", "BEFORE DELETE", Log("6c"));
        Trg(Lax, "ks_al_g6_b", "BEFORE DELETE", Log("6b"));
        Trg(Lax, "ks_al_g6_a", "BEFORE DELETE", Log("6a"));
        Trg(Lax, "ks_al_g7_b", "BEFORE INSERT", Add("7b"), "ks_al_h");
        Trg(Lax, "ks_al_g7_n", "BEFORE INSERT", Add("7n"), "ks_al_h");
        Trg(Lax, "ks_al_g8_p", "AFTER INSERT", Log("8p"), "ks_al_h");
        Trg(Lax, "ks_al_g8_q", "AFTER INSERT", Log("8q"), "ks_al_h");
        DatabaseSchema src = service.LoadSchema(db);

        // ---- destinazione
        DropTriggersOnG();
        Trg(Lax, "ks_al_g1_z", "BEFORE INSERT", Add("1"));          // gruppo 1: quello in mezzo ha testo diverso
        Trg(Lax, "ks_al_g1_m", "BEFORE INSERT", Add("X"));
        Trg(Lax, "ks_al_g1_a", "BEFORE INSERT", Add("3"));
        Trg(Lax, "ks_al_g2_a", "BEFORE UPDATE", Add("2"));          // gruppo 2: stessi testi, ordine rovesciato
        Trg(Lax, "ks_al_g2_b", "BEFORE UPDATE", Add("1"));
        Trg(Lax, "ks_al_g3_c", "AFTER INSERT", Log("3c"));          // gruppo 3: manca quello in mezzo
        Trg(Lax, "ks_al_g3_a", "AFTER INSERT", Log("3a"));
        Trg(Lax, "ks_al_g4_b", "AFTER UPDATE", Log(Long4b), "ks_al_h");   // gruppo 4: il primo ha solo il modo diverso
        Trg(Lax, "ks_al_g4_a", "AFTER UPDATE", Log("4a"), "ks_al_h");
        Trg(Lax, "ks_al_g5_b", "AFTER DELETE", Log("5b"));          // gruppo 5: uno in piu in mezzo, il resto uguale
        Trg(Lax, "ks_al_g5_x", "AFTER DELETE", Log("5x"));
        Trg(Lax, "ks_al_g5_a", "AFTER DELETE", Log("5a"));
        Trg(Lax, "ks_al_g6_c", "BEFORE DELETE", Log("6c"));         // gruppo 6: solo l'ultimo ha testo diverso
        Trg(Lax, "ks_al_g6_b", "BEFORE DELETE", Log("6b"));
        Trg(Lax, "ks_al_g6_a", "BEFORE DELETE", Log("6A"));
        Trg(Lax, "ks_al_g7_b", "BEFORE INSERT", Add("7b"), "ks_al_h");    // gruppo 7: il secondo sta su un altro evento
        Trg(Lax, "ks_al_g7_n", "BEFORE UPDATE", Add("7n"), "ks_al_h");
        Trg(Lax, "ks_al_g8_p", "AFTER INSERT", Log("8P"), "ks_al_h");     // gruppo 8: tutti e due hanno testo diverso
        Trg(Lax, "ks_al_g8_q", "AFTER INSERT", Log("8Q"), "ks_al_h");
        DatabaseSchema dst = service.LoadSchema(db);

        Func<DatabaseSchema, List<DiffItem>> compare = target => new SchemaComparer(definer).Compare(src, target)
            .Where(d => d.Name.StartsWith("ks_al_g", StringComparison.OrdinalIgnoreCase)).ToList();
        List<DiffItem> diffs = compare(dst);
        Func<string, DiffItem> t = name => Find(diffs, ObjectKind.Trigger, name);
        Func<string, bool> same = name => t(name) != null && !t(name).HasChanges;
        Func<string, bool> redo = name => t(name) != null && t(name).HasChanges && t(name).ApplyStatements.Any(x => x.TrimStart().StartsWith("CREATE ", StringComparison.OrdinalIgnoreCase));

        Check("T01", same("ks_al_g1_z") && redo("ks_al_g1_m"), "gruppo 1: il primo resta, quello col testo diverso viene ricreato");
        Check("T02", redo("ks_al_g1_a") && t("ks_al_g1_a").Details.Any(x => x.IndexOf("ordine", StringComparison.OrdinalIgnoreCase) >= 0),
            "gruppo 1: quello che segue viene ricreato per conservare l'ordine, e il dettaglio lo dice");
        Check("T03", redo("ks_al_g2_b") && redo("ks_al_g2_a"), "gruppo 2: stessi testi in ordine rovesciato = differenza");
        Check("T04", same("ks_al_g3_c") && t("ks_al_g3_b") != null && t("ks_al_g3_b").Status == DiffStatus.MissingInTarget && redo("ks_al_g3_a"),
            "gruppo 3: quello mancante viene creato e quello che lo segue ricreato dopo di lui");
        Check("T05", redo("ks_al_g4_b") && SetBeforeDrop(t("ks_al_g4_b"), Strict) && redo("ks_al_g4_a") && SetBeforeDrop(t("ks_al_g4_a"), Lax),
            "gruppo 4: trigger col solo modo diverso ricreato col modo della sorgente, e il seguente dopo di lui col suo");
        DiffItem gx = t("ks_al_g5_x");
        Check("T06", same("ks_al_g5_b") && same("ks_al_g5_a") && gx != null && gx.Status == DiffStatus.ExtraInTarget && gx.DestructiveStatements.Count == 1,
            "gruppo 5: uno in piu in mezzo non fa ricreare gli altri, che sono gia nell'ordine giusto");
        Check("T20", diffs.Count(d => d.Name == "ks_al_g7_n") == 1 && redo("ks_al_g7_n") && t("ks_al_g7_n").DestructiveStatements.Count == 0 && same("ks_al_g7_b"),
            "gruppo 7: il trigger che in destinazione sta su un altro evento e una sola differenza, senza DROP distruttivi a parte");
        Check("T07", same("ks_al_g6_c") && same("ks_al_g6_b") && redo("ks_al_g6_a"), "gruppo 6: si ricrea solo l'ultimo, non tutto il gruppo");

        // ---- selezione parziale: si spuntano solo il trigger di mezzo del gruppo 1 e il primo del gruppo 8
        string partialScript = new AlignmentScriptGenerator().Generate(db, db, definer,
            UiOrder(diffs.Where(d => d.Name == "ks_al_g1_m" || d.Name == "ks_al_g8_p")), false);
        ScriptExecutionResult partial = service.ExecuteScript(partialScript);
        diffs = compare(service.LoadSchema(db));
        string midBody = Scalar("SELECT ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'ks_al_g1_m'") ?? "";
        Check("T08", partial.Success && midBody.Contains("'2'") && OrderOf("BEFORE", "INSERT") == "ks_al_g1_z,ks_al_g1_m,ks_al_g1_a" &&
                     !diffs.Any(d => d.HasChanges && d.Name.StartsWith("ks_al_g1_", StringComparison.OrdinalIgnoreCase)),
            "spuntato solo il trigger di mezzo: il successivo (uguale) viene ricreato dopo di lui e il gruppo e subito in ordine (" + OrderOf("BEFORE", "INSERT") + ")");
        Check("T23", partialScript.Contains("aggiunto per conservare l'ordine") && !partialScript.Contains("ks_al_g8_q") &&
                     OrderOf("AFTER", "INSERT", "ks_al_h") == "ks_al_g8_q,ks_al_g8_p" && t("ks_al_g8_p") != null && t("ks_al_g8_p").HasChanges,
            "spuntato solo il primo di due trigger entrambi diversi: l'altro non viene toccato e il riconfronto segnala ancora quello spuntato (" + OrderOf("AFTER", "INSERT", "ks_al_h") + ")");

        // ---- allineamento completo, con gli oggetti nell'ordine della maschera
        ScriptExecutionResult run = service.ExecuteScript(new AlignmentScriptGenerator().Generate(db, db, definer, UiOrder(diffs), false));
        Check("T09", run.Success, "lo script dei trigger si esegue senza errori" + (run.Success ? "" : ": " + Short(run.ErrorMessage)));
        Check("T10", OrderOf("BEFORE", "INSERT") == "ks_al_g1_z,ks_al_g1_m,ks_al_g1_a", "gruppo 1 nell'ordine della sorgente (" + OrderOf("BEFORE", "INSERT") + ")");
        Check("T11", OrderOf("BEFORE", "UPDATE") == "ks_al_g2_b,ks_al_g2_a", "gruppo 2 nell'ordine della sorgente (" + OrderOf("BEFORE", "UPDATE") + ")");
        Check("T12", OrderOf("AFTER", "INSERT") == "ks_al_g3_c,ks_al_g3_b,ks_al_g3_a", "gruppo 3 nell'ordine della sorgente (" + OrderOf("AFTER", "INSERT") + ")");
        Check("T13", OrderOf("AFTER", "UPDATE", "ks_al_h") == "ks_al_g4_b,ks_al_g4_a" && SameMode(ModeOf("TRIGGERS", "TRIGGER", "ks_al_g4_b"), Strict) && SameMode(ModeOf("TRIGGERS", "TRIGGER", "ks_al_g4_a"), Lax),
            "gruppo 4 nell'ordine della sorgente e ognuno col suo modo");
        Check("T14", OrderOf("AFTER", "DELETE") == "ks_al_g5_b,ks_al_g5_a", "gruppo 5: quello in piu e stato tolto, gli altri in ordine (" + OrderOf("AFTER", "DELETE") + ")");
        Check("T15", OrderOf("BEFORE", "DELETE") == "ks_al_g6_c,ks_al_g6_b,ks_al_g6_a", "gruppo 6 nell'ordine della sorgente");

        // ---- comportamento: l'ordine si vede nei dati
        Exec("SET SESSION sql_mode = '" + Lax + "'");
        Exec("DELETE FROM ks_al_log");
        Exec("INSERT INTO ks_al_g (id) VALUES (1)");
        string s1 = Scalar("SELECT s FROM ks_al_g WHERE id = 1");
        string l1 = LogText();
        Check("T16", s1 == "123" && l1 == "3c,3b,3a", "inserimento: i trigger scattano nell'ordine della sorgente (" + s1 + " / " + l1 + ")");
        Exec("UPDATE ks_al_g SET id = 2 WHERE id = 1");
        string s2 = Scalar("SELECT s FROM ks_al_g WHERE id = 2");
        string l2 = LogText();
        Check("T17", s2 == "12312", "modifica: i trigger scattano nell'ordine della sorgente (" + s2 + ")");
        Exec("DELETE FROM ks_al_g WHERE id = 2");
        string l3 = LogText();
        Check("T18", l3 == "6c,6b,6a,5b,5a", "cancellazione: i trigger scattano nell'ordine della sorgente (" + l3 + ")");

        Check("T21", OrderOf("BEFORE", "INSERT", "ks_al_h") == "ks_al_g7_b,ks_al_g7_n" && OrderOf("BEFORE", "UPDATE", "ks_al_h") == null,
            "gruppo 7: il trigger e tornato sul suo evento, in coda al gruppo giusto");
        Exec("INSERT INTO ks_al_h (id) VALUES (1)");
        string l8 = LogText();
        Check("T24", OrderOf("AFTER", "INSERT", "ks_al_h") == "ks_al_g8_p,ks_al_g8_q" && l8 == "8p,8q", "gruppo 8: dopo l'allineamento completo e in ordine, col testo della sorgente (" + l8 + ")");
        int e4 = ErrorOf("UPDATE ks_al_h SET s = 'x' WHERE id = 1");
        string l4 = LogText();
        Check("T22", e4 == 1406 && l4 == "" && Scalar("SELECT s FROM ks_al_h WHERE id = 1") == "7b7n",
            "gruppo 4: il trigger rigoroso rifiuta il testo troppo lungo invece di tagliarlo (errore " + e4 + ", registro '" + l4 + "')");

        List<DiffItem> again = compare(service.LoadSchema(db)).Where(d => d.HasChanges).ToList();
        Check("T19", again.Count == 0, "il riconfronto dei trigger non trova piu differenze" + (again.Count == 0 ? "" : ": " + string.Join(",", again.Select(d => d.Name))));
    }

    // ------------------------------------------------------------------ U. prove in memoria (nessun database)

    /// <summary>Due schemi costruiti a mano, con nomi diversi e utenza diversa, come due database veri.</summary>
    private static void Unit()
    {
        const string body = " PROCEDURE `u_p`(IN p INT)\nBEGIN\n  SELECT `id` FROM `src_db`.`t` WHERE `id` = p;\nEND";
        string create = "CREATE DEFINER=`root`@`localhost`" + body;
        var definer = new MySqlUser { User = "utente_dst", Host = "%" };

        // modo rigoroso in sorgente, non rigoroso in destinazione, stesso testo
        DiffItem d = UnitCompare(create, Strict, create.Replace("src_db", "dst_db"), Lax, definer);
        Check("U01", d != null && d.Status == DiffStatus.Different && SetBeforeDrop(d, Strict) && RestoresScriptMode(d), "due database con nomi diversi: solo modo diverso = Differente, col modo della sorgente");
        string made = d == null ? "" : string.Join("\n", d.ApplyStatements);
        Check("U02", made.Contains("DEFINER=`utente_dst`@`%`") && !made.Contains("root") && !made.Contains("src_db") && !made.Contains("dst_db"), "l'utenza della destinazione e i nomi dei database restano trattati come prima");

        // stesso modo scritto in ordine diverso e con spazi: nessuna differenza
        d = UnitCompare(create, "NO_ZERO_DATE, STRICT_TRANS_TABLES", create, "strict_trans_tables,NO_ZERO_DATE", definer);
        Check("U03", d != null && d.Status == DiffStatus.Identical && !d.HasChanges, "stesso insieme di modi in altro ordine: Identico");

        // modo vuoto contro modo non vuoto: differenza; vuoto contro vuoto: nessuna
        d = UnitCompare(create, "", create, Lax, definer);
        Check("U04", d != null && d.Status == DiffStatus.Different && SetBeforeDrop(d, ""), "modo vuoto in sorgente e non vuoto in destinazione: Differente");
        d = UnitCompare(create, "", create, "", definer);
        Check("U05", d != null && !d.HasChanges, "modo vuoto da tutte e due le parti: Identico");

        // modo della sorgente non leggibile: niente DROP ne CREATE, ma l'oggetto resta visibile fra le differenze
        d = UnitCompare(create, null, create.Replace("p;", "p + 1;"), Lax, definer);
        bool noDdl = d != null && !d.ApplyStatements.Any(x => x.TrimStart().StartsWith("DROP ", StringComparison.OrdinalIgnoreCase) || x.TrimStart().StartsWith("CREATE ", StringComparison.OrdinalIgnoreCase));
        Check("U06", noDdl && d.HasChanges && d.ApplyStatements.All(x => x.TrimStart().StartsWith("--")), "modo della sorgente non leggibile: nessun DROP/CREATE e la differenza resta visibile");
        // modo della destinazione non leggibile, testo uguale: non si puo dire Identico
        d = UnitCompare(create, Strict, create, null, definer);
        Check("U07", d != null && d.HasChanges && SetBeforeDrop(d, Strict), "modo della destinazione non leggibile: l'oggetto viene riallineato col modo della sorgente");

        UnitTriggers(definer);
    }

    /// <summary>Trigger costruiti a mano: nome, tabella, momento ed evento, posizione, testo del corpo, modo.</summary>
    private static RoutineObject UnitTrigger(string name, string table, string when, int order, string body, string mode, bool withGroup)
    {
        string[] parts = when.Split(' ');
        string create = "CREATE DEFINER=`root`@`localhost` TRIGGER `" + name + "` " + when + " ON `" + table + "` FOR EACH ROW " + body;
        string normalized = Regex.Replace(create, @"\s*DEFINER\s*=\s*`[^`]+`\s*@\s*`[^`]+`", string.Empty);
        var o = new RoutineObject { Name = name, Kind = ObjectKind.Trigger, CreateStatement = create, NormalizedBody = normalized };
        Set(o, "SqlMode", mode);
        if (withGroup)
        {
            Set(o, "TriggerGroup", table + "|" + parts[0] + "|" + parts[1]);
            Set(o, "ActionOrder", order);
        }
        return o;
    }

    private static void Set(object target, string property, object value)
    {
        // i campi nuovi esistono solo dopo la correzione: si impostano per nome, cosi il banco si compila anche sul codice di prima
        System.Reflection.PropertyInfo prop = target.GetType().GetProperty(property);
        if (prop != null) prop.SetValue(target, value, null);
    }

    private static List<DiffItem> UnitTriggerCompare(MySqlUser definer, RoutineObject[] source, RoutineObject[] target)
    {
        var src = new DatabaseSchema { DatabaseName = "src_db" };
        var dst = new DatabaseSchema { DatabaseName = "dst_db" };
        foreach (RoutineObject o in source) src.Triggers[o.Name] = o;
        foreach (RoutineObject o in target) dst.Triggers[o.Name] = o;
        return new SchemaComparer(definer).Compare(src, dst);
    }

    private static string Changed(List<DiffItem> diffs)
    {
        return string.Join(",", diffs.Where(d => d.HasChanges).OrderBy(d => d.Name, StringComparer.Ordinal).Select(d => d.Name));
    }

    private static void UnitTriggers(MySqlUser definer)
    {
        const string bi = "BEFORE INSERT";
        Func<string, string, int, string, RoutineObject> t = (name, table, order, body) => UnitTrigger(name, table, bi, order, "SET NEW.s = '" + body + "'", Lax, true);

        // posizioni non contigue e nome della tabella con maiuscole diverse: stesso ordine relativo = nessuna differenza
        List<DiffItem> d = UnitTriggerCompare(definer,
            new[] { t("u_b", "Tab", 1, "b"), t("u_a", "Tab", 3, "a") },
            new[] { UnitTrigger("u_b", "tab", bi, 1, "SET NEW.s = 'b'", Lax, true), UnitTrigger("u_a", "tab", bi, 2, "SET NEW.s = 'a'", Lax, true) });
        Check("U08", Changed(d) == "", "stesso ordine relativo, posizioni non contigue: Identico (" + Changed(d) + ")");

        // ordine rovesciato, testi uguali: tutto il gruppo e differenza
        d = UnitTriggerCompare(definer,
            new[] { t("u_b", "tab", 1, "b"), t("u_a", "tab", 2, "a") },
            new[] { t("u_b", "tab", 2, "b"), t("u_a", "tab", 1, "a") });
        Check("U09", Changed(d) == "u_a,u_b", "ordine rovesciato in memoria: i due trigger sono da ricreare (" + Changed(d) + ")");

        // trigger in piu in destinazione davanti agli altri: l'ordine relativo dei comuni e giusto, non si ricrea niente
        d = UnitTriggerCompare(definer,
            new[] { t("u_b", "tab", 1, "b"), t("u_a", "tab", 2, "a") },
            new[] { t("u_x", "tab", 1, "x"), t("u_b", "tab", 2, "b"), t("u_a", "tab", 3, "a") });
        DiffItem extra = d.FirstOrDefault(x => x.Name == "u_x");
        Check("U10", Changed(d) == "u_x" && extra != null && extra.Status == DiffStatus.ExtraInTarget, "trigger in piu davanti: solo lui e differenza (" + Changed(d) + ")");

        // gruppi diversi non si influenzano: cambia un gruppo, l'altro (stessa tabella, altro evento) resta
        d = UnitTriggerCompare(definer,
            new[] { t("u_b", "tab", 1, "b"), t("u_a", "tab", 2, "a"), UnitTrigger("u_k", "tab", "BEFORE UPDATE", 1, "SET NEW.s = 'k'", Lax, true), UnitTrigger("u_j", "tab", "BEFORE UPDATE", 2, "SET NEW.s = 'j'", Lax, true) },
            new[] { t("u_b", "tab", 1, "B"), t("u_a", "tab", 2, "a"), UnitTrigger("u_k", "tab", "BEFORE UPDATE", 1, "SET NEW.s = 'k'", Lax, true), UnitTrigger("u_j", "tab", "BEFORE UPDATE", 2, "SET NEW.s = 'j'", Lax, true) });
        Check("U11", Changed(d) == "u_a,u_b", "un gruppo cambia, l'altro gruppo della stessa tabella non viene toccato (" + Changed(d) + ")");

        // lo script: la maschera passa i trigger per nome, il generatore li scrive nell'ordine della sorgente
        string script = new AlignmentScriptGenerator().Generate("src_db", "dst_db", definer, UiOrder(d), false);
        int ib = script.IndexOf("TRIGGER `u_b` BEFORE", StringComparison.Ordinal), ia = script.IndexOf("TRIGGER `u_a` BEFORE", StringComparison.Ordinal);
        Check("U12", ib >= 0 && ia > ib, "nello script il primo della sorgente viene ricreato prima del secondo, anche se la maschera li passa per nome");

        // undici trigger nello stesso gruppo, tutti da creare: la posizione 10 viene dopo la 2 (non in ordine di testo)
        var many = Enumerable.Range(1, 11).Select(i => t("u_" + (char)('l' - i), "tab", i, "v" + i)).ToArray();
        d = UnitTriggerCompare(definer, many, new RoutineObject[0]);
        script = new AlignmentScriptGenerator().Generate("src_db", "dst_db", definer, UiOrder(d), false);
        var found = many.Select(o => script.IndexOf("TRIGGER `" + o.Name + "` BEFORE", StringComparison.Ordinal)).ToList();
        Check("U14", found.All(x => x >= 0) && found.SequenceEqual(found.OrderBy(x => x)), "undici trigger da creare: lo script li crea nell'ordine della sorgente");

        // gruppo non leggibile da tutte e due le parti: come prima (uno per uno), piu il modo
        d = UnitTriggerCompare(definer,
            new[] { UnitTrigger("u_b", "tab", bi, 0, "SET NEW.s = 'b'", Strict, false), UnitTrigger("u_a", "tab", bi, 0, "SET NEW.s = 'a'", Lax, false) },
            new[] { UnitTrigger("u_b", "tab", bi, 0, "SET NEW.s = 'b'", Lax, false), UnitTrigger("u_a", "tab", bi, 0, "SET NEW.s = 'a'", Lax, false) });
        DiffItem ub = d.FirstOrDefault(x => x.Name == "u_b");
        Check("U13", ub != null && ub.HasChanges && NoDdl(ub) && Changed(d) == "u_b", "gruppo non leggibile nella sorgente: il trigger diverso resta visibile ma non viene ricreato");

        // coda con un trigger non ricreabile (modo non leggibile): non si ricrea nessuno della coda, tutti restano visibili
        RoutineObject noMode = UnitTrigger("u_c", "tab", bi, 3, "SET NEW.s = 'c'", null, true);
        d = UnitTriggerCompare(definer,
            new[] { t("u_a", "tab", 1, "a"), t("u_b", "tab", 2, "b"), noMode },
            new[] { t("u_a", "tab", 1, "a"), t("u_b", "tab", 2, "B"), t("u_c", "tab", 3, "c") });
        Check("U15", Changed(d) == "u_b,u_c" && d.Where(x => x.HasChanges).All(NoDdl), "coda con un trigger non ricreabile: nessun DROP nella coda, le voci restano visibili (" + Changed(d) + ")");

        // selezione parziale: scelto solo il primo; il successivo uguale viene aggiunto, quello diverso no
        d = UnitTriggerCompare(definer,
            new[] { t("u_b", "tab", 1, "b"), t("u_a", "tab", 2, "a"), t("u_c", "tab", 3, "c") },
            new[] { t("u_b", "tab", 1, "B"), t("u_a", "tab", 2, "a"), t("u_c", "tab", 3, "C") });
        script = new AlignmentScriptGenerator().Generate("src_db", "dst_db", definer, d.Where(x => x.Name == "u_b").ToList(), false);
        ib = script.IndexOf("TRIGGER `u_b` BEFORE", StringComparison.Ordinal);
        ia = script.IndexOf("TRIGGER `u_a` BEFORE", StringComparison.Ordinal);
        Check("U16", ib >= 0 && ia > ib && script.IndexOf("`u_c`", StringComparison.Ordinal) < 0, "scelto solo il primo: lo script aggiunge il successivo uguale e non tocca quello col testo diverso");
        // scelto solo un trigger da spostare (nessun contenuto cambia): non trascina quelli col testo diverso
        script = new AlignmentScriptGenerator().Generate("src_db", "dst_db", definer, d.Where(x => x.Name == "u_a").ToList(), false);
        Check("U17", script.IndexOf("TRIGGER `u_a` BEFORE", StringComparison.Ordinal) >= 0 && script.IndexOf("`u_b`", StringComparison.Ordinal) < 0 && script.IndexOf("`u_c`", StringComparison.Ordinal) < 0,
            "scelto solo un trigger da spostare: lo script contiene solo lui");
    }

    private static bool NoDdl(DiffItem item)
    {
        return item.ApplyStatements.Count > 0 && item.ApplyStatements.All(x => x.TrimStart().StartsWith("--"));
    }

    private static DiffItem UnitCompare(string srcCreate, string srcMode, string dstCreate, string dstMode, MySqlUser definer)
    {
        var src = new DatabaseSchema { DatabaseName = "src_db" };
        var dst = new DatabaseSchema { DatabaseName = "dst_db" };
        src.Procedures["u_p"] = UnitRoutine(srcCreate, srcMode, "src_db");
        dst.Procedures["u_p"] = UnitRoutine(dstCreate, dstMode, "dst_db");
        return new SchemaComparer(definer).Compare(src, dst).FirstOrDefault(x => x.Name == "u_p");
    }

    private static RoutineObject UnitRoutine(string create, string mode, string db)
    {
        // come fa la lettura vera: testo senza DEFINER e senza il nome del proprio database
        string normalized = Regex.Replace(create, @"\s*DEFINER\s*=\s*`[^`]+`\s*@\s*`[^`]+`", string.Empty);
        normalized = normalized.Replace("`" + db + "`.", string.Empty);
        var o = new RoutineObject { Name = "u_p", Kind = ObjectKind.Procedure, CreateStatement = create, NormalizedBody = normalized };
        Set(o, "SqlMode", mode);
        return o;
    }

    // ------------------------------------------------------------------ controlli

    private static void Check(string id, bool ok, string what)
    {
        if (ok) _ok++; else _fail++;
        Console.WriteLine((ok ? "OK   " : "FAIL ") + id + " " + what);
    }

    private static DiffItem Find(List<DiffItem> diffs, ObjectKind kind, string name)
    {
        return diffs.FirstOrDefault(d => d.Kind == kind && string.Equals(d.Name, name, StringComparison.OrdinalIgnoreCase));
    }

    private static string ModeKey(string mode)
    {
        return string.Join(",", (mode ?? "\u0001").Split(',').Select(x => x.Trim().ToUpperInvariant())
            .Where(x => x.Length > 0).OrderBy(x => x, StringComparer.Ordinal));
    }

    private static bool SameMode(string a, string b) { return ModeKey(a) == ModeKey(b); }

    /// <summary>Fra le istruzioni dell'oggetto c'e un SET SESSION sql_mode col modo atteso PRIMA del DROP e del CREATE.</summary>
    private static bool SetBeforeDrop(DiffItem item, string expectedMode)
    {
        if (item == null) return false;
        List<string> st = item.ApplyStatements;
        int drop = st.FindIndex(x => x.TrimStart().StartsWith("DROP ", StringComparison.OrdinalIgnoreCase));
        int create = st.FindIndex(x => x.TrimStart().StartsWith("CREATE ", StringComparison.OrdinalIgnoreCase));
        int set = st.FindIndex(x => SetMode.IsMatch(x));
        if (set < 0 || drop < 0 || create < 0 || set > drop || drop > create) return false;
        return SameMode(SetMode.Match(st[set]).Groups[1].Value, expectedMode);
    }

    /// <summary>L'ultima istruzione dell'oggetto riporta la sessione al modo dello script (quello dell'intestazione).</summary>
    private static bool RestoresScriptMode(DiffItem item)
    {
        if (item == null || item.ApplyStatements.Count == 0) return false;
        Match m = SetMode.Match(item.ApplyStatements[item.ApplyStatements.Count - 1]);
        return m.Success && SameMode(m.Groups[1].Value, Lax);
    }

    // ------------------------------------------------------------------ SQL di servizio

    private static void Exec(string sql)
    {
        using (var cmd = new MySqlCommand(sql, _conn)) cmd.ExecuteNonQuery();
    }

    private static void Create(string mode, string sql)
    {
        Exec("SET SESSION sql_mode = '" + mode + "'");
        Exec(sql);
    }

    private static int ErrorOf(string sql)
    {
        try { Exec(sql); return 0; }
        catch (MySqlException ex) { return ex.Number; }
    }

    private static string Scalar(string sql)
    {
        using (var cmd = new MySqlCommand(sql, _conn))
        {
            object v = cmd.ExecuteScalar();
            if (v == null || v == DBNull.Value) return null;
            byte[] b = v as byte[];
            return b != null ? System.Text.Encoding.UTF8.GetString(b) : Convert.ToString(v, System.Globalization.CultureInfo.InvariantCulture);
        }
    }

    private static string ModeOf(string view, string prefix, string name)
    {
        return Scalar("SELECT SQL_MODE FROM information_schema." + view + " WHERE " + prefix + "_SCHEMA = DATABASE() AND " +
                      prefix + "_NAME = '" + name + "'");
    }

    private static List<string> Names(string sql)
    {
        var list = new List<string>();
        using (var cmd = new MySqlCommand(sql, _conn))
        using (var r = cmd.ExecuteReader())
            while (r.Read())
            {
                object v = r.GetValue(0);
                byte[] b = v as byte[];
                list.Add(b != null ? System.Text.Encoding.UTF8.GetString(b) : Convert.ToString(v));
            }
        return list;
    }

    /// <summary>Cancella SOLO gli oggetti di prova (prefisso ks_al_), letti per nome da information_schema.</summary>
    private static void DropScratch()
    {
        // modo noto: il LIKE con la barra rovesciata non deve dipendere dal modo lasciato dall'ultima creazione
        Exec("SET SESSION sql_mode = '" + Lax + "'");
        const string like = " LIKE 'ks\\_al\\_%'";
        foreach (string n in Names("SELECT EVENT_NAME FROM information_schema.EVENTS WHERE EVENT_SCHEMA = DATABASE() AND EVENT_NAME" + like))
            Exec("DROP EVENT IF EXISTS `" + n + "`");
        foreach (string n in Names("SELECT TRIGGER_NAME FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME" + like))
            Exec("DROP TRIGGER IF EXISTS `" + n + "`");
        foreach (string n in Names("SELECT ROUTINE_NAME FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND ROUTINE_NAME" + like))
            Exec("DROP PROCEDURE IF EXISTS `" + n + "`");
        foreach (string n in Names("SELECT ROUTINE_NAME FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'FUNCTION' AND ROUTINE_NAME" + like))
            Exec("DROP FUNCTION IF EXISTS `" + n + "`");
        foreach (string n in Names("SELECT TABLE_NAME FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME" + like))
            Exec("DROP VIEW IF EXISTS `" + n + "`");
        foreach (string n in Names("SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE' AND TABLE_NAME" + like))
            Exec("DROP TABLE IF EXISTS `" + n + "`");
    }

    /// <summary>
    /// Impronta di routine, trigger, eventi, tabelle, viste e colonne dello schema: una riga per oggetto (tipo, nome,
    /// codice di controllo di modo SQL, utenza, testo). Il LAB e condiviso con altre sessioni: se alla fine l'impronta
    /// e diversa, Differences dice QUALI oggetti sono cambiati, cosi si distingue il lavoro di un altro dal proprio.
    /// </summary>
    private static string Fingerprint()
    {
        var lines = new List<string>();
        lines.AddRange(Names("SELECT CONCAT('ROUTINE ', ROUTINE_NAME, ' ', CRC32(CONCAT_WS('|', ROUTINE_TYPE, SQL_MODE, SECURITY_TYPE, DEFINER, MD5(ROUTINE_DEFINITION)))) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE()"));
        lines.AddRange(Names("SELECT CONCAT('TRIGGER ', TRIGGER_NAME, ' ', CRC32(CONCAT_WS('|', EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, ACTION_ORDER, SQL_MODE, DEFINER, MD5(ACTION_STATEMENT)))) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE()"));
        lines.AddRange(Names("SELECT CONCAT('EVENT ', EVENT_NAME, ' ', CRC32(CONCAT_WS('|', SQL_MODE, STATUS, DEFINER, MD5(EVENT_DEFINITION)))) FROM information_schema.EVENTS WHERE EVENT_SCHEMA = DATABASE()"));
        lines.AddRange(Names("SELECT CONCAT('TABLE ', TABLE_NAME, ' ', TABLE_TYPE) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE()"));
        lines.AddRange(Names("SELECT CONCAT('VIEW ', TABLE_NAME, ' ', CRC32(CONCAT_WS('|', DEFINER, SECURITY_TYPE, MD5(VIEW_DEFINITION)))) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE()"));
        lines.AddRange(Names("SELECT CONCAT('COLUMNS ', TABLE_NAME, ' ', COUNT(*), ':', SUM(CRC32(CONCAT_WS('|', COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE)))) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() GROUP BY TABLE_NAME"));
        // LAB condiviso: gli oggetti di prova che ALTRE sessioni stanno usando (prefissi dichiarati da chi lancia) restano fuori
        string[] others = (Environment.GetEnvironmentVariable("KS_LAB_ALTRUI") ?? "").Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries).Select(x => x.Trim()).Where(x => x.Length > 0).ToArray();
        if (others.Length > 0)
            lines = lines.Where(l => { string[] parts = l.Split(' '); return parts.Length < 2 || !others.Any(o => parts[1].StartsWith(o, StringComparison.OrdinalIgnoreCase)); }).ToList();
        lines.Sort(StringComparer.Ordinal);
        return string.Join("\n", lines);
    }

    /// <summary>Gli oggetti (tipo e nome) che compaiono in una sola delle due impronte, al massimo otto.</summary>
    private static string Differences(string before, string after)
    {
        var a = new HashSet<string>(before.Split('\n'));
        var b = new HashSet<string>(after.Split('\n'));
        var names = a.Except(b).Concat(b.Except(a)).Select(x => string.Join(" ", x.Split(' ').Take(2))).Distinct().OrderBy(x => x, StringComparer.Ordinal).ToList();
        return string.Join(", ", names.Take(8)) + (names.Count > 8 ? " e altri " + (names.Count - 8) : "");
    }

    private static string Short(string s)
    {
        s = (s ?? string.Empty).Replace("\r", " ").Replace("\n", " ");
        return s.Length > 300 ? s.Substring(0, 300) : s;
    }
}
