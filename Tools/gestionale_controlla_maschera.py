#!/usr/bin/env python3
"""Controllo delle maschere del gestionale contro lo standard (KEEPSTORE_GESTIONALE_SCHERMATE.md, sezione 7, punto 37, e sezione 8 «KeepStore Tratto»).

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


# Modello «KeepStore Tratto» (sezione 8): vale per le maschere con "modello": "tratto" in gestionale_standard.json
TRATTO_COLORI = {"E8E4DA", "F6F5F0", "FBFAF6", "F2F0E9", "E4E2DA", "A9A496", "9C9585", "CFCBC0", "C4BFB2", "2E323A", "EFD674", "F3E6AE", "EAF1F8", "762C42",
                 "5F2235", "FDFBF7", "B71C1C", "DCE9F7", "1D4ED8", "17171A"}
TRATTO_CARATTERI = {11.0, 12.0, 15.0, 22.0}
TRATTO_TINTA = ("TastoCarta", "IntestazioneCarta", "BarraPulsantiCarta", "BarraStatoCarta", "RicercaCarta", "SegmentiCarta", "TargaCarta", "TestoGuidaCarta", "SchedaAiutoCampo")


def senza_commenti(codice):
    """Un commento non e una prova: si guardano solo le righe di codice."""
    return "\n".join(r for r in codice.splitlines() if not r.lstrip().startswith("'"))


class Maschera:
    def __init__(self, designer):
        self.file, self.nome = designer, re.sub(r"\.designer$", "", designer.stem, flags=re.I)
        testo = designer.read_text("utf-8-sig")
        self.tipi = dict(re.findall(r"^\s*(?:Friend|Private|Protected|Public) WithEvents (\w+) As (?:New )?([\w.]+)", testo, re.M))
        self.prop = {}
        for c, p, v in re.findall(r"^\s*Me\.(\w+)\.([\w.]+) = (.*)$", testo, re.M):
            self.prop.setdefault(c, {})[p] = v.strip()
        self.finestra = {p: v.strip() for p, v in re.findall(r"^\s*Me\.(BackColor|ForeColor|Font|MinimumSize|MaximumSize|FormBorderStyle) = (.*)$", testo, re.M)}
        self.padre, self.lato = {}, {}  # lato: Panel1 o Panel2 di uno SplitContainer, ognuno con le sue coordinate
        for p, lato, c in re.findall(r"^\s*Me\.(\w+)(?:\.(\w+))?\.Controls\.Add\(Me\.(\w+)[,)]", testo, re.M):
            self.padre[c], self.lato[c] = p, lato
        vb = designer.with_name(self.nome + ".vb")
        codice = vb.read_text("utf-8-sig", errors="replace") if vb.exists() else ""
        self.codice = senza_commenti(codice)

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
    for elenco in ("ovvi", "deroghe", "i_senza_campo", "filtri"):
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
        # Una «i» che spiega un gruppo di tasti o un riquadro non ha un campo: si dichiara, col suo motivo
        if m.testo(i, "Serve") and not campo and i not in regola.get("i_senza_campo", {}):
            no("aiuto", f"{i}: la «i» non dice a quale campo appartiene (Campo)")
        if not m.testo(i, "Serve") and not (chiave and f'Case "{chiave}"' in tutti_i_codici):
            no("aiuto", f"{i}: la «i» non ha il suo testo")
    # Le finestre piccole possono collegarle con GuidaFinestra, che crea AiutoCampi e gestisce i tasti per tutte
    guida_comune = re.search(r"New GuidaFinestra\(Me, ", m.codice) and re.search(r"Class GuidaFinestra\b.*New AiutoCampi\(.*\.GestisciTasto\(", tutti_i_codici, re.S)
    if regola.get("aiuti_in"):  # un pannello di un'altra finestra, nella stessa cartella: le «i» le collega lei
        ospite = m.file.with_name(regola["aiuti_in"] + ".vb")
        testo = senza_commenti(ospite.read_text("cp1252", errors="replace")) if ospite.exists() else ""
        guida_comune = guida_comune or re.search(r"New AiutoCampi\(Me, ", testo) and ".GestisciTasto(" in testo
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


def campi_vicini(m):
    """Coppie di campi troppo vicini o fuori colonna (sezione 8.8 ter), dalle posizioni scritte nel Designer.

    Si confrontano solo i campi dello stesso contenitore; un campo da solo nella sua cornice (alta come una casella)
    vale con la misura della cornice; una cornice piu alta e un riquadro, che ha la sua regola (8.8 quater).
    Spunte e pulsanti di scelta restano fuori: un gruppo di spunte sta giustamente piu stretto."""
    def e_campo(c):
        return m.tipi.get(c, "").split(".")[-1] in CAMPI and not re.search(r"Check|Radio", m.tipi[c])
    def posto(c):
        p, d = (re.search(r"\((-?\d+), (-?\d+)\)", m.valore(c, k)) for k in ("Location", "Size"))
        return tuple(int(x) for x in p.groups() + d.groups()) if p and d else None
    gruppi = {}
    for c in filter(e_campo, m.tipi):
        p = m.padre.get(c)
        if p in m.di("RicercaCarta"):
            continue
        if p in m.di("CorniceCarta") and sum(q == p for q in m.padre.values()) == 1 and posto(p) and posto(p)[3] <= 46:
            c, p = p, m.padre.get(p)
        if posto(c):
            gruppi.setdefault((p, m.lato.get(c, "")), []).append((c, *posto(c)))
    nascosto = lambda c: m.valore(c, "Visible") == "False"
    for campi in gruppi.values():
        # Il primo campo di ogni riga: sono loro a formare la colonna («dal … al …» ha un secondo campo che comincia piu a destra)
        primi = {c for c, x, y, l, h in campi if not any(x2 < x and min(y + h, y2 + h2) > max(y, y2) for _, x2, y2, _, h2 in campi)}
        for i, (a, ax, ay, al, ah) in enumerate(campi):
            for b, bx, by, bl, bh in campi[i + 1:]:
                sopra, accanto = min(ax + al, bx + bl) - max(ax, bx), min(ay + ah, by + bh) - max(ay, by)
                if sopra > 0 and accanto > 0:
                    if not nascosto(a) and not nascosto(b):
                        yield f"{a} e {b}: uno sopra l'altro (se si vedono uno alla volta, uno dei due nasce con Visible = False)"
                    continue
                if sopra > 0 and -accanto < 12:
                    yield f"{a} e {b}: {-accanto} di spazio fra le righe, ne servono almeno 12"
                elif accanto > 0 and -sopra < 16:
                    yield f"{a} e {b}: {-sopra} di spazio sulla stessa riga, ne servono almeno 16"
                if sopra > 0 and ax != bx and (abs(ax - bx) < 24 or {a, b} <= primi):
                    yield f"{a} e {b}: non incolonnati, cominciano a {ax} e {bx}"


def sezioni(m, tipo, filtri=()):
    """Ogni gruppo di campi sta in un riquadro col suo nome (sezione 8.8 quater). In un elenco i filtri fuori dalla ricerca si dichiarano
    in "filtri", col motivo: gli altri campi sono della scheda accanto alla griglia."""
    tutte = m.di("SezioneCarta")
    def dentro(c):
        visti = set()
        while c in m.padre and c not in visti:
            visti.add(c)
            c = m.padre[c]
            if c in tutte or c in m.di("RicercaCarta"):
                return True
        return False
    if tipo in ("elenco", "scheda", "dialogo"):
        sciolti = [c for c, t in m.tipi.items() if t.split(".")[-1] in CAMPI and c not in filtri and not dentro(c)]
        if sciolti:
            yield f"campi fuori da una sezione (SezioneCarta): {', '.join(sciolti[:4])}{' ...' if len(sciolti) > 4 else ''}"
    for s in tutte:
        if not m.testo(s, "Titolo"):
            yield f"{s}: sezione senza nome"
        if not re.search(r"IconaCarta\.(?!Nessuna)\w+$", m.valore(s, "Icona")):
            yield f"{s}: sezione senza icona"


def tratto(m, regola):
    """Colori, caratteri, icone e tasti del modello «KeepStore Tratto»."""
    e = []
    def no(punto, frase):
        if punto not in regola.get("deroghe", {}):
            e.append(f"[{punto}] {frase}")
    for tipo in TRATTO_TINTA:
        for c in m.di(tipo):
            if not m.valore(c, "Tinta").endswith("TintaCarta.Modello"):
                no("tratto tinta", f"{c}: la tinta non e quella del modello")
    # A tutto lo spazio fra il menu e il bordo (PO 30/12/2026): restano piccole solo le domande; un pannello sta dentro un'altra schermata
    if regola.get("tipo") not in ("pannello", "domanda"):
        # Prima istruzione del gestore di Load: altrove potrebbe non partire mai
        if not re.search(r"^[^\n]*\bSub \w+\([^\n]*\bHandles [^\n]*\b(?:Me|MyBase)\.Load\b[^\n]*\n\s*(?:Call )?DisegnaForm\(Me\)", m.codice, re.M | re.I):
            no("tratto spazio", "si apre in miniatura: DisegnaForm(Me) non e la prima riga del Load")
        if re.search(r"DisegnaForm\(Me,", m.codice, re.I):
            no("tratto spazio", "DisegnaForm con un secondo valore non usa tutta la larghezza")
        if "MaximumSize" in m.finestra or re.search(r"^\s*(?:Me\.)?MaximumSize = ", m.codice, re.M):
            no("tratto spazio", "MaximumSize impedisce di usare tutto lo spazio")
        if "Fixed" in m.finestra.get("FormBorderStyle", ""):
            no("tratto spazio", "il bordo fisso e solo per domande e messaggi")
        minima = re.search(r"Size\((\d+), (\d+)\)", m.finestra.get("MinimumSize", ""))
        if minima and (int(minima.group(1)) > 938 or int(minima.group(2)) > 572):
            no("tratto spazio", f"MinimumSize {minima.group(1)} x {minima.group(2)}: nella finestra stretta ci sono 938 x 572")
    for frase in campi_vicini(m):
        no("tratto campi", frase)
    for frase in sezioni(m, regola.get("tipo"), regola.get("filtri", {})):
        no("tratto sezioni", frase)
    # Fondo e carattere della maschera stessa: i controlli li ereditano
    for chiave in ("BackColor", "Font"):
        if chiave not in m.finestra:
            no("tratto finestra", f"la maschera non dichiara {chiave} nel Designer")
    for c, p in [("maschera", m.finestra), *m.prop.items()]:
        for chiave, v in p.items():
            f = re.search(r'Font\("([^"]+)", ([\d.]+)!?', v) if chiave.endswith("Font") else None
            if f and (not f.group(1) in ("Segoe UI", "Segoe UI Semibold") or float(f.group(2)) not in TRATTO_CARATTERI):
                no("tratto carattere", f"{c}.{chiave}: {f.group(1)} {f.group(2)} (Segoe UI 11, 12, 15 o 22)")
            if chiave in ("BackColor", "ForeColor", "ColoreIcona") and (c == "maschera" or m.tipi.get(c, "").startswith(("KeepStore.", "System.Windows.Forms."))):
                rgb = re.findall(r"CType\((\d+), Byte\)", v) or re.findall(r"FromArgb\((\d+), (\d+), (\d+)\)", v)
                rgb = list(rgb[0]) if rgb and isinstance(rgb[0], tuple) else rgb
                esa = "".join(f"{int(x):02X}" for x in rgb[-3:]) if len(rgb) >= 3 else ""
                # I colori scritti per nome: soltanto il trasparente: il nero e quello del logo, #17171A
                nome = re.search(r"\b(?:Color|SystemColors)\.(?!FromArgb)(\w+)$", v)
                if (esa and esa not in TRATTO_COLORI) or (nome and nome.group(1) not in ("Transparent", "Empty")):
                    no("tratto colore", f"{c}.{chiave}: {'#' + esa if esa else v} non e un colore del modello")
    in_basso = [t for t in m.di("TastoCarta") if m.padre.get(t) in m.di("BarraPulsantiCarta")]
    # Tasti in basso alti 46 nella barra da 60 (PO 30/12/2026: un quinto piu alti di prima)
    for c, alto in [(t, 46) for t in in_basso] + [(b, 60) for b in m.di("BarraPulsantiCarta")]:
        misura = re.search(r"Size\((\d+), (\d+)\)", m.valore(c, "Size"))
        if not misura or int(misura.group(2)) != alto:
            no("tratto altezza", f"{c}: alto {misura.group(2) if misura else '?'}, il modello vuole {alto}")
    for t in in_basso:
        if not re.search(r"IconaCarta\.(?!Nessuna)\w+$", m.valore(t, "Icona")):
            no("tratto icona", f"{t}: manca l'icona del modello")
        if m.testo(t).startswith("Elimina") and m.valore(t, "ADestra") != "True":
            no("tratto tasti", f"{t}: Elimina non e staccato a destra")
        if m.testo(t).startswith("Elimina") and m.valore(t, "Primario") == "True":
            no("tratto tasti", f"{t}: Elimina non puo essere il tasto pieno")
    # Due tasti pieni solo se non si vedono mai insieme (Nuovo e Salva): si dichiarano nella deroga
    if in_basso and sum(m.valore(t, "Primario") == "True" for t in in_basso) != 1:
        no("tratto tasto pieno", "nella barra in basso ci vuole un solo tasto pieno, l'azione principale")
    for g in m.di("GuidaCarta"):
        if not re.search(r"Size\(380, ", m.valore(g, "Size")):
            no("tratto guida", f"{g}: la guida e larga 380")
    if regola.get("tipo") not in ("domanda", None):
        if not m.di("TestoGuidaCarta"):
            no("tratto guida", "manca la guida")
        if not m.di("MarcaAiuto"):
            no("tratto aiuto", "manca la «i» delle informazioni")
        for t in m.di("IntestazioneCarta"):
            if not m.testo(t, "Titolo") or not m.testo(t, "Frase"):
                no("tratto testata", f"{t}: servono titolo e frase")
    if re.search(r"Segoe MDL2|\.Glifo = ", m.codice):
        no("tratto icona", "il codice usa le icone di Windows")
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
        regola = regole.get(m.nome, {})
        e = controlla(m, regola, codici)
        # Chi usa la tinta del modello deve dichiararlo, e chi lo dichiara deve rispettarlo tutto
        usa = any(m.valore(c, "Tinta").endswith("TintaCarta.Modello") for c in m.prop)
        if regola.get("modello") == "tratto":
            e += tratto(m, regola)
        elif usa or regola.get("modello"):
            e.append('[elenco] usa la tinta del modello: dichiarare "modello": "tratto" in gestionale_standard.json')
        errori += len(e)
        print(f"{'OK     ' if not e else 'MANCA  '} {m.nome}: {len(m.di('MarcaAiuto'))} «i»" + (f", {len(e)} mancanze" if e else ""))
        for x in e:
            print("    " + x)
    print("STANDARD RISPETTATO" if not errori else f"STANDARD NON RISPETTATO: {errori} mancanze")
    return 1 if errori else 0


if __name__ == "__main__":
    sys.exit(main())
