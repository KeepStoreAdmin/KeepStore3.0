#!/usr/bin/env python3
"""Controllo delle maschere del gestionale contro lo standard (KEEPSTORE_GESTIONALE_SCHERMATE.md, sezione 7, punto 37).

  py -3 -I Tools/gestionale_controlla_maschera.py <cartella KeepStore del gestionale> [nome maschera ...]

Trova da solo le maschere nello stile KeepStore (quelle coi controlli Carta), legge Designer e codice in sola lettura ed esce con 1
se manca qualcosa. Tipo della maschera, campi ovvi e deroghe stanno in gestionale_standard.json, ognuno col suo motivo: una maschera
nuova che non e nell'elenco NON passa. Si lancia prima di ogni consegna al PO e prima di ogni commit del gestionale.
"""
import json, re, sys
from pathlib import Path

CAMPI = ("EditBox", "TextBox", "UIComboBox", "UICheckBox", "CheckBox", "ComboBox", "CalendarCombo", "IntegerUpDown", "NumericEditBox",
         "MultiColumnCombo", "RadioButton", "UIRadioButton")
# «domanda» = finestra con una sola scelta, tutta scritta: niente intestazione, barra di stato e guida
TIPI = {"elenco", "scheda", "dialogo", "pannello", "domanda"}
# Sigle d'uso comune ammesse (punto 25d); tutto il resto si scrive intero
ABBREVIATI = re.compile(r"(?<![\w.])(Cod|Prov|Rag|Soc|Descr|Desc|Tel|Num|Nr|Qta|Q\.t|Ind|Rif|Imp|Tot|Abil|Dest|Mag|Cat|Forn|Cli|Art|Ns|Vs|Pag|Val|Perc)\.(?!\w)|\bmax\b", re.I)


class Maschera:
    def __init__(self, designer):
        self.file, self.nome = designer, re.sub(r"\.designer$", "", designer.stem, flags=re.I)
        testo = designer.read_text("utf-8-sig")
        self.tipi = dict(re.findall(r"^\s*(?:Friend|Private|Protected|Public) WithEvents (\w+) As (?:New )?([\w.]+)", testo, re.M))
        self.prop = {}
        for c, p, v in re.findall(r"^\s*Me\.(\w+)\.([\w.]+) = (.*)$", testo, re.M):
            self.prop.setdefault(c, {})[p] = v.strip()
        self.padre = {}
        for p, c in re.findall(r"^\s*Me\.(\w+)(?:\.\w+)?\.Controls\.Add\(Me\.(\w+)[,)]", testo, re.M):
            self.padre[c] = p
        vb = designer.with_name(self.nome + ".vb")
        codice = vb.read_text("utf-8-sig", errors="replace") if vb.exists() else ""
        # Un commento non e una prova: si guardano solo le righe di codice
        self.codice = "\n".join(r for r in codice.splitlines() if not r.lstrip().startswith("'"))

    def di(self, tipo):
        return [c for c, t in self.tipi.items() if t.split(".")[-1] == tipo]

    def valore(self, c, p):
        return self.prop.get(c, {}).get(p, "")

    def testo(self, c, p="Text"):
        m = re.fullmatch(r'"((?:[^"]|"")*)"', self.valore(c, p))
        return m.group(1).replace('""', '"') if m else ""


def controlla(m, regola, tutti_i_codici):
    e = []
    def no(punto, frase):
        if punto not in regola.get("deroghe", {}):
            e.append(f"[{punto}] {frase}")
    for elenco in ("ovvi", "deroghe"):
        for voce, motivo in regola.get(elenco, {}).items():
            if len(str(motivo).strip()) < 8:
                e.append(f"[elenco] {elenco}: «{voce}» senza il motivo")
    for c in regola.get("ovvi", {}):
        if c not in m.tipi:
            e.append(f"[elenco] ovvi: {c} non esiste piu nella maschera")
    tipo = regola.get("tipo")
    if tipo not in TIPI:
        return [f"[elenco] maschera non dichiarata in gestionale_standard.json: indicare il tipo ({', '.join(sorted(TIPI))})"]

    if tipo not in ("pannello", "domanda"):
        for classe, nome in (("IntestazioneCarta", "l'intestazione"), ("BarraPulsantiCarta", "la barra dei tasti in basso"),
                             ("BarraStatoCarta", "la barra di stato"), ("CorniceCarta", "la cornice della griglia"), ("TestoGuidaCarta", "la guida")):
            if not m.di(classe):
                no("struttura", f"manca {nome} ({classe})")
        for b in m.di("BarraPulsantiCarta"):
            if not m.valore(b, "Dock").endswith(".Bottom"):
                no("struttura", f"{b} non e in basso")
    if tipo == "elenco":
        ricerca = m.di("RicercaCarta")
        if not ricerca:
            no("ricerca", "manca la casella di ricerca")
        elif not any(m.valore(r, "MostraSvuota") == "True" for r in ricerca):
            no("ricerca", "la ricerca non ha la «×» per svuotare")
        tasti = {m.testo(t) for t in m.di("TastoCarta")}
        if "Scegli colonne" not in tasti:
            no("colonne", "manca il tasto «Scegli colonne»")
        griglia = regola.get("griglia") or next(iter(m.di("GridEX")), None)
        if griglia not in m.tipi:
            no("griglia", "manca la griglia")
        else:
            if m.valore(griglia, "GroupByBoxVisible") == "False" and not any("aggruppa" in t for t in tasti):
                no("raggruppa", f"{griglia}: la riga per raggruppare e spenta e non c'e un tasto che la apre")
            if not m.valore(griglia, "FilterMode").endswith(".Automatic"):
                no("filtri", f"{griglia}: manca la riga dei filtri sotto i titoli")

    ovvi, marche, coperti = regola.get("ovvi", {}), m.di("MarcaAiuto"), set()
    for i in marche:
        campo = re.fullmatch(r"Me\.(\w+)", m.valore(i, "Campo"))
        fratelli = [c for c, p in m.padre.items() if p == m.padre.get(i)]
        coperti.update([campo.group(1)] if campo else fratelli)
        chiave = m.testo(i, "Chiave")
        if m.testo(i, "Serve") and not campo:
            no("aiuto", f"{i}: la «i» non dice a quale campo appartiene (Campo)")
        if not m.testo(i, "Serve") and not (chiave and f'Case "{chiave}"' in tutti_i_codici):
            no("aiuto", f"{i}: la «i» non ha il suo testo")
    # Le finestre piccole possono collegarle con GuidaFinestra, che crea AiutoCampi e gestisce i tasti per tutte
    guida_comune = re.search(r"New GuidaFinestra\(Me, ", m.codice) and re.search(r"Class GuidaFinestra\b.*New AiutoCampi\(.*\.GestisciTasto\(", tutti_i_codici, re.S)
    if any(m.testo(i, "Serve") for i in marche) and not guida_comune and not re.search(r"New AiutoCampi\(.*\.GestisciTasto\(", m.codice, re.S):
        no("aiuto", "le «i» non sono collegate (AiutoCampi alla fine del Load e GestisciTasto nel KeyDown)")
    if any(m.testo(i, "Chiave") for i in marche) and "Marca_MouseEnter" not in m.codice and tipo != "pannello":
        no("aiuto", "la «i» non si apre passandoci sopra")
    dentro_ricerca = {c for c, p in m.padre.items() if p in m.di("RicercaCarta")}
    for c, t in m.tipi.items():
        if t.split(".")[-1] in CAMPI and c not in coperti and c not in ovvi and c not in dentro_ricerca:
            no("aiuto", f"{c}: campo senza «i» e non dichiarato ovvio")
    for c in regola.get("con_i", []):
        if c not in coperti:
            no("aiuto", f"{c}: deve avere la «i»")
    for col in regola.get("colonne_con_i", []):
        if not re.search(rf'"{re.escape(col)}"[^§]{{0,220}}?HeaderToolTip = ', m.codice):
            no("aiuto", f"colonna «{col}» senza spiegazione nel titolo")
    if regola.get("colonne_con_i") and not re.search(r"LarghezzaTitolo|TitoliInteri", m.codice):
        no("titoli", "larghezza dei titoli non calcolata con StileCarta: con la «i» si tagliano")

    for t in m.di("TastoCarta"):
        if not m.testo(t):
            no("tasti", f"{t}: tasto senza nome")
    for c, p in m.prop.items():
        for chiave in ("Text", "Titolo", "Frase"):
            trovata = ABBREVIATI.search(m.testo(c, chiave))
            if trovata:
                no("nomi", f"{c}: nome abbreviato «{trovata.group(0)}»")
        for chiave, v in p.items():
            f = re.search(r'Font\("([^"]+)", ([\d.]+)!?', v) if chiave.endswith("Font") else None
            if f and (not f.group(1).startswith(("Segoe UI", "Segoe MDL2")) or float(f.group(2)) < 10):
                no("carattere", f"{c}.{chiave}: {f.group(1)} {f.group(2)} (serve Segoe UI da 10 in su)")
    # Dopo ApplicaStileGriglia una maschera non deve rimettere i valori di Janus
    if re.search(r"\.HideSelection = [\w.]*HideSelection\.HideSelection|\.VisualStyle = Janus\.Windows\.GridEX\.VisualStyle\.(?!Standard)", m.codice):
        no("riga scelta", "il codice della maschera rimette lo stile di Janus sopra il nostro")
    if tipo == "elenco" and "RowCount" in m.codice:
        no("conteggio", "si conta con RowCount, che conta anche i gruppi: usare RecordCount o StileCarta.Conteggio")
    if re.search(r"New (?:TastoCarta|MarcaAiuto|CorniceCarta|BarraPulsantiCarta|IntestazioneCarta)\b(?!\(\) \{)", m.codice):
        no("designer", "un controllo dello stile e creato nel codice: deve stare nel Designer")
    return e


def parte_comune(radice):
    """Regole che valgono per tutte le maschere perche stanno in un posto solo: se si perdono li, si perdono ovunque."""
    def codice(nome):
        f = next(iter(radice.rglob(nome)), None)
        return "\n".join(r for r in f.read_text("utf-8-sig").splitlines() if not r.lstrip().startswith("'")) if f else ""
    griglia = re.search(r"Sub ApplicaStileGriglia\b.*?End Sub", codice("StileKeepStore.vb"), re.S)
    griglia = griglia.group(0) if griglia else ""
    servono = (("riga scelta", r"SelectedFormatStyle, ColoreSelezione", "la riga scelta non e gialla"),
               ("riga scelta", r"HideSelection = [\w.]*HighlightInactive", "la riga scelta perde il giallo quando si lavora fuori dalla griglia"),
               ("riga scelta", r"ThemedAreas = ", "i temi di Janus coprono i colori di intestazioni e fascia dei gruppi"))
    e = [f"[{p}] {frase}" for p, regola, frase in servono if not re.search(regola, griglia)]
    temi = re.search(r"ThemedAreas = (.*?)\n\s*(?!ThemedArea)\w", griglia, re.S)
    if temi and re.search(r"ThemedArea\.(All|Headers|GroupByBox|RowHeaders)\b", temi.group(1)):
        e.append("[riga scelta] i temi di Janus sono accesi su intestazioni o fascia dei gruppi")
    return e


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) < 2:
        print(__doc__); return 2
    radice, scelte = Path(sys.argv[1]), set(sys.argv[2:])
    regole = json.loads(Path(__file__).with_name("gestionale_standard.json").read_text("utf-8"))["maschere"]
    maschere = [Maschera(f) for f in sorted(radice.rglob("*.[Dd]esigner.vb")) if "obj" not in f.parts
                and re.search(r"As (?:New )?KeepStore\.(BarraPulsantiCarta|CorniceCarta|IntestazioneCarta)\b", f.read_text("utf-8-sig", errors="replace"))]
    codici = "\n".join(m.codice for m in maschere)
    codici += "\n".join(f.read_text("utf-8-sig", errors="replace") for f in radice.rglob("*Finestre.vb") if "obj" not in f.parts)
    ignote = (set(regole) | scelte) - {m.nome for m in maschere}
    errori = len(ignote)
    for n in sorted(ignote):
        print(f"NON TROVATA {n}")
    comune = parte_comune(radice)
    errori += len(comune)
    print(f"{'MANCA  ' if comune else 'OK     '} parte comune")
    for x in comune:
        print("    " + x)
    for m in maschere:
        if scelte and m.nome not in scelte:
            continue
        e = controlla(m, regole.get(m.nome, {}), codici)
        errori += len(e)
        print(f"{'OK     ' if not e else 'MANCA  '} {m.nome}: {len(m.di('MarcaAiuto'))} «i»" + (f", {len(e)} mancanze" if e else ""))
        for x in e:
            print("    " + x)
    print("STANDARD RISPETTATO" if not errori else f"STANDARD NON RISPETTATO: {errori} mancanze")
    return 1 if errori else 0


if __name__ == "__main__":
    sys.exit(main())
