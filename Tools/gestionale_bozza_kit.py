#!/usr/bin/env python3
"""Kit di stile per le bozze delle maschere del gestionale (KEEPSTORE_GESTIONALE_SCHERMATE.md, sezione 7, punto 26).

I colori e le icone NON si scrivono a mano: si leggono dal codice vero del gestionale, in sola lettura.

  crea <cartella KeepStore del gestionale> <cartella di uscita>   scrive kit.css e kit.js
  controlla <bozza.html> <cartella KeepStore del gestionale>      esce con 1 se la bozza si discosta dallo stile
"""
import re, sys
from pathlib import Path

MASCHERE = ("Forms/Anagrafica/frmListaArticoli.Designer.vb", "Forms/Anagrafica/frmSettori2.Designer.vb",
            "Forms/Utility/frmBannerV2.Designer.vb")
# Tasti che le maschere rifatte non hanno ancora: prendono la tinta di un tasto approvato.
PROPOSTI = {"stampa": ("Anteprima", 0xE749), "raggruppa": ("Modifica", 0xE8FD), "permessi": ("Modifica", 0xE72E),
            "invia": ("Modifica", 0xE715), "sospendi": ("Elimina", 0xE711), "pubblica": ("Salva", 0xE73E),
            "nascondi": ("Riattiva", 0xED1A), "apri": ("Modifica", 0xE8A7)}
# Segnali gia approvati fuori da StileCarta.vb: "i", avvisi, stato, riga selezionata.
SEGNALI = {"rosso": "#B5302A", "selezione": "#EFD674", "info": "#1F5FA8", "info-fondo": "#E8F0FA", "avviso": "#C06A00",
           "avviso-fondo": "#FFF3DF", "avviso-testo": "#6B3A00", "ok": "#2E7D32", "ok-testo": "#1B5E20", "ok-fondo": "#E3F1E3",
           "bianco": "#FFFFFF", "nero": "#000000"}


def leggi(p):
    return Path(p).read_text(encoding="utf-8-sig", errors="replace")


def tavolozza(repo):
    t = leggi(Path(repo) / "Forms/Standard/StileCarta.vb")
    blocco = t[t.index("bozza B, PO 22/12/2026"):]
    blocco = blocco[:blocco.index("End If")]
    v = {n.lower(): "#" + a + b + c for n, a, b, c in
         re.findall(r"Colore(\w+) = Color\.FromArgb\(&H(\w\w), &H(\w\w), &H(\w\w)\)", blocco)}
    if len(v) < 15:
        raise SystemExit("StileCarta.vb e cambiato: tavolozza non riconosciuta")
    return v


def tasti(repo):
    out = {}
    for m in MASCHERE:
        t = leggi(Path(repo) / m)
        for nome, cod in re.findall(r"Me\.tasto(\w+)\.Glifo = .*?ChrW\((\d+)\)", t):
            col = {}
            for prop in ("ColoreIcona", "FondoIcona"):
                q = re.search(r"Me\.tasto%s\.%s = .*?FromArgb\((.*?)\)\s*$" % (nome, prop), t, re.M)
                n = [int(x) for x in re.findall(r"CType\((\d+)|\b(\d+)\b", q.group(1)) for x in x if x][:3] if q else []
                if len(n) != 3:
                    raise SystemExit(f"{m}: colore di tasto{nome} non riconosciuto")
                col[prop] = "#%02X%02X%02X" % tuple(n)
            out.setdefault(nome, (int(cod), col["ColoreIcona"], col["FondoIcona"]))
    return out


def crea(repo):
    v, t = tavolozza(repo), tasti(repo)
    v.update(SEGNALI)
    righe = "".join(f"--{k}:{c.upper()};" for k, c in v.items())
    icone = {k.lower(): x for k, x in t.items()}
    for k, (come, cod) in PROPOSTI.items():
        icone[k] = (cod, t[come][1], t[come][2])
    righe += "".join(f"--t-{k}:{c};" for k, (_, c, _) in icone.items())
    css = "/*KIT-INIZIO generato da gestionale_bozza_kit.py: non modificare a mano*/\n:root{" + righe + "}\n"
    css += """.btn{font:600 14.3px "Segoe UI",Arial,sans-serif;color:var(--nero);height:34px;padding:0 14px 0 10px;border:1px solid var(--bordo);border-radius:5px;background:var(--tastofondo);display:inline-flex;align-items:center;gap:6px;position:relative;overflow:hidden;white-space:nowrap;cursor:pointer;flex:none}
.btn.solo{padding:0 12px}.btn:hover{border-color:var(--rosso);background:var(--bianco)}.btn:focus{outline:2px solid var(--rosso);outline-offset:-1px}
.btn:disabled{background:var(--finestra);border-color:var(--bordotenue);color:var(--tenue);cursor:default}.btn:disabled .ic{background:none!important;color:var(--tenue)!important}
.btn.pri:not(:disabled):before{content:"";position:absolute;left:0;top:0;border-top:9px solid var(--rosso);border-right:9px solid transparent}
.ic{width:24px;height:24px;border-radius:5px;display:inline-flex;align-items:center;justify-content:center;font:17px/1 "Segoe Fluent Icons","Segoe MDL2 Assets";-webkit-text-stroke:.5px currentColor;flex:none}.noic .ic{display:none}
.btn.gui{height:30px;border-radius:15px;padding:0 10px 0 5px}.gui i{width:22px;height:22px;border-radius:50%;border:3px solid var(--rosso);font:700 13px/16px "Segoe UI";text-align:center;background:var(--bianco)}.gui u{text-decoration:none;font-size:12.5px;border:1px solid var(--bordo);border-radius:3px;padding:0 4px;background:var(--chiave)}
"""
    css += """/* riquadri di sezione: striscia con icona, bordo e colore proprio */
.pan{background:var(--riquadro);border:1px solid var(--bordo);border-top:3px solid var(--tinta);min-width:0}.pan>h3{margin:0;height:30px;display:flex;align-items:center;gap:8px;padding:0 10px;background:var(--intestazionecolonna);border-bottom:1px solid var(--linea);font-size:14.7px;font-weight:700}
.pan>h3 .ic{width:22px;height:22px;font-size:15px}.pan>h3 em{margin-left:auto;font-style:normal;display:flex;gap:6px}.pan>div{padding:7px 10px 3px}
/* elenco e scheda affiancati */
.ec{display:grid;grid-template-columns:430px 1fr;gap:10px;height:100%}.sin,.des{display:flex;flex-direction:column;gap:8px;min-height:0;min-width:0}.sb{display:flex;gap:8px;align-items:center;flex:none;min-height:34px}
.cs{flex:none;height:30px;font:inherit;padding:2px 8px;border:1px solid var(--bordo);background:var(--campo)}.cs:focus{outline:2px solid var(--rosso)}
.lista{flex:1;min-height:0;overflow:auto;border:1px solid var(--bordo);background:var(--campo)}.lista button{display:block;width:100%;text-align:left;font:inherit;border:0;border-bottom:1px solid var(--linea);background:var(--campo);padding:4px 10px 5px 14px;cursor:pointer;color:var(--nero)}
.lista button:hover{background:var(--bianco)}.lista button.on{background:var(--selezione);box-shadow:inset 4px 0 var(--rosso)}.lista button:focus{outline:2px solid var(--rosso);outline-offset:-2px}.lista span{display:block;font-size:13.3px;color:var(--nota);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.lista p{padding:4px 12px}
.lista button>div{display:flex;gap:8px;align-items:center}.lista b{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.lista .spenta b,.lista .spenta span{color:var(--rossotesto)}
.tag{font-style:normal;font-size:12px;font-weight:600;padding:0 6px;border:1px solid;border-radius:3px;background:var(--bianco);white-space:nowrap;flex:none;color:var(--nota)}.tag.p{color:var(--ok-testo)}.tag.m{color:var(--rossotesto)}.tag.n{color:var(--info)}
"""
    css += "".join(f".i-{k}{{color:{c};background:{f}}}" for k, (_, c, f) in icone.items()) + "\n/*KIT-FINE*/"
    js = "/*KIT-JS*/const GLIFI={" + ",".join(f"{k}:{c}" for k, (c, _, _) in icone.items()) + "};\n"
    js += """const IC=(g,c)=>`<span class="ic i-${c||g}">${String.fromCharCode(c?g:GLIFI[g])}</span>`;
const B=(g,t,on="",pri=0)=>`<button class="btn ${g?"":"solo"} ${pri?"pri":""}" ${on}>${g?IC(g):""}${t}</button>`;
const BGUIDA=on=>`<button class="btn gui" tabindex="-1" ${on}><i>?</i>Guida <u>F1</u></button>`;/*KIT-JS-FINE*/"""
    return css, js


def controlla(bozza, repo):
    css, js = crea(repo)
    t, err = leggi(bozza), []
    if css not in t:
        err.append("manca il kit CSS, oppure e stato modificato a mano o e vecchio: rifare con «crea»")
    if js not in t:
        err.append("manca il kit dei tasti, oppure e stato modificato a mano o e vecchio: rifare con «crea»")
    r = t.replace(css, "").replace(js, "")
    stile = "\n".join(re.findall(r"<style>(.*?)</style>", r, re.S))
    corpo = re.sub(r"<style>.*?</style>", "", r, flags=re.S)
    for s in re.findall(r"([^{}]+)\{", stile):
        if re.search(r"\.(btn|ic|gui|pri|solo)(?![\w-])", s):
            err.append("regola fuori dal kit che cambia i tasti: " + s.strip()[:80])
    for m in re.finditer(r"class=\"(btn|ic)\b[^\"]*\"[^>]*>", corpo):
        err.append("tasto scritto a mano, si usa B(): " + m.group(0)[:80])
    for regola in re.findall(r"[^{}]+\{[^{}]*\}", stile):
        sel = regola.split("{")[0].strip()
        if ".prova" in sel or sel == "body":
            continue
        for c in re.findall(r"#[0-9A-Fa-f]{3,8}\b", regola):
            err.append(f"colore scritto a mano {c} in {sel[:60]}")
    for c in re.findall(r"style=\"[^\"]*(#[0-9A-Fa-f]{3,8})", corpo):
        err.append("colore scritto a mano nel testo: " + c)
    return err


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "crea":
        c, j = crea(sys.argv[2])
        Path(sys.argv[3], "kit.css").write_text(c, encoding="utf-8", newline="\n")
        Path(sys.argv[3], "kit.js").write_text(j, encoding="utf-8", newline="\n")
        print("kit creato")
    elif len(sys.argv) == 4 and sys.argv[1] == "controlla":
        e = controlla(sys.argv[2], sys.argv[3])
        print("\n".join(e[:40]) if e else "STILE CONFORME")
        print(f"errori: {len(e)}")
        sys.exit(1 if e else 0)
    else:
        raise SystemExit(__doc__)
