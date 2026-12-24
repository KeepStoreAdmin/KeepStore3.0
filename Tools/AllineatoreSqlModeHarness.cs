// GESTIONALE-ALLINEATORE-SQLMODE-1A. Banco di prova del programma di allineamento dei database (MySqlSchemaAligner,
// repository del gestionale). Si compila INSIEME ai file veri Models/*.cs e Services/*.cs del programma (li passa
// Tools/Test-AllineatoreSqlMode.ps1) e usa solo le loro classi pubbliche: lettura dello schema, confronto, generazione
// dello script, esecuzione, riconfronto. Gira SOLO sul LAB e solo su oggetti di prova col prefisso ks_al_, che crea
// e cancella da se; alla fine l'impronta del LAB deve essere identica a quella di partenza.
// "Sorgente" e "destinazione" sono due letture dello stesso schema in due momenti: prima gli oggetti di prova sono
// creati come li ha la sorgente (alcuni in modo SQL rigoroso), poi sono rimessi come li avrebbe una destinazione
// allineata dal programma di oggi (tutti non rigorosi, alcuni con testo diverso).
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
            Check("A11", t2 != null && t2.Status == DiffStatus.Identical && !t2.HasChanges, "trigger con solo modo diverso: non ricreato (limite dichiarato: ordine dei trigger)");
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
                    Check("Z01", after == before, "LAB identico alla partenza");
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
        // il campo del modo esiste solo dopo la correzione: si imposta per nome, cosi il banco si compila anche sul codice di prima
        System.Reflection.PropertyInfo prop = typeof(RoutineObject).GetProperty("SqlMode");
        if (prop != null) prop.SetValue(o, mode, null);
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

    /// <summary>Impronta di routine, trigger, eventi, tabelle e viste dello schema (nomi, modo SQL, testo).</summary>
    private static string Fingerprint()
    {
        return string.Join("/", new[]
        {
            Scalar("SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', ROUTINE_NAME, ROUTINE_TYPE, SQL_MODE, SECURITY_TYPE, DEFINER, MD5(ROUTINE_DEFINITION)))), 0)) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE()"),
            Scalar("SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', TRIGGER_NAME, EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, ACTION_ORDER, SQL_MODE, DEFINER, MD5(ACTION_STATEMENT)))), 0)) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE()"),
            Scalar("SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', EVENT_NAME, SQL_MODE, STATUS, DEFINER, MD5(EVENT_DEFINITION)))), 0)) FROM information_schema.EVENTS WHERE EVENT_SCHEMA = DATABASE()"),
            Scalar("SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', TABLE_NAME, TABLE_TYPE))), 0)) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE()"),
            Scalar("SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', TABLE_NAME, DEFINER, SECURITY_TYPE, MD5(VIEW_DEFINITION)))), 0)) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE()"),
            Scalar("SELECT CONCAT(COUNT(*), ':', COALESCE(SUM(CRC32(CONCAT_WS('|', TABLE_NAME, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE))), 0)) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE()")
        });
    }

    private static string Short(string s)
    {
        s = (s ?? string.Empty).Replace("\r", " ").Replace("\n", " ");
        return s.Length > 300 ? s.Substring(0, 300) : s;
    }
}
