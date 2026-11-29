# KS-GOV-TEAM-1A - genera il manuale operativo in Word (.docx) e PDF dai documenti Markdown del repository.
# Il manuale e DERIVATO: la fonte resta il Markdown (AGENTS.md e docs/). Ogni copia stampa lo SHA di Git dei documenti usati.
# Requisiti: py -3 con python-docx e markdown (py -3 -m pip install --user python-docx markdown); Microsoft Edge per il PDF.
# Uso:  py -3 Tools\New-KeepStoreManual.py            (scrive docs\manuale\KeepStore_Manuale_Operativo.docx e .pdf)
import os, re, subprocess, sys, tempfile, datetime

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO, "docs", "manuale")
SOURCES = [
    ("Team e flusso di lavoro", "docs/KEEPSTORE_TEAM_E_FLUSSO.md", None),
    ("Ripresa da GitHub su un altro PC", "docs/KEEPSTORE_RIPRESA_DA_GITHUB.md", None),
    ("Registro dei task: in corso e in coda", "docs/KEEPSTORE_TASK_REGISTER.md", "## 2."),
]


def git(*args):
    return subprocess.run(["git", "-C", REPO] + list(args), capture_output=True, text=True, encoding="utf-8").stdout.strip()


def read_source(rel, stop):
    text = open(os.path.join(REPO, rel), encoding="utf-8").read().replace("\r\n", "\n")
    if stop and stop in text:
        text = text[: text.index(stop)]
    lines = text.split("\n")
    if lines and lines[0].startswith("# "):
        lines = lines[1:]
    return "\n".join(lines).strip() + "\n"


def strip_md(s):
    s = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", s)
    return s


def add_inline(par, text):
    # **grassetto** e `codice`; i collegamenti diventano testo.
    text = strip_md(text)
    for part in re.split(r"(\*\*[^*]+\*\*|`[^`]+`)", text):
        if not part:
            continue
        if part.startswith("**") and part.endswith("**"):
            r = par.add_run(part[2:-2]); r.bold = True
        elif part.startswith("`") and part.endswith("`"):
            r = par.add_run(part[1:-1]); r.font.name = "Consolas"
        else:
            par.add_run(part)


def build_docx(path, sha, date, sections):
    from docx import Document
    from docx.shared import Pt
    doc = Document()
    doc.styles["Normal"].font.name = "Calibri"
    doc.styles["Normal"].font.size = Pt(10)
    doc.add_heading("KeepStore - Manuale operativo del team", 0)
    p = doc.add_paragraph()
    add_inline(p, "Documento **derivato** dai file Markdown del repository KeepStoreAdmin/KeepStore3.0 (la fonte vincolante resta `AGENTS.md` e la cartella `docs`). Revisione sorgente: commit `%s` del %s. Per aggiornarlo: `py -3 Tools\\New-KeepStoreManual.py`." % (sha, date))
    for title, body in sections:
        doc.add_heading(title, 1)
        lines = body.split("\n")
        i = 0
        while i < len(lines):
            line = lines[i]
            if not line.strip():
                i += 1; continue
            if line.startswith("|"):
                rows = []
                while i < len(lines) and lines[i].startswith("|"):
                    cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                    if not all(re.fullmatch(r":?-{3,}:?", c) for c in cells):
                        rows.append(cells)
                    i += 1
                if rows:
                    t = doc.add_table(rows=len(rows), cols=max(len(r) for r in rows))
                    t.style = "Table Grid"
                    for ri, r in enumerate(rows):
                        for ci, c in enumerate(r):
                            cell = t.cell(ri, ci)
                            cell.text = ""
                            add_inline(cell.paragraphs[0], c)
                            if ri == 0:
                                for run in cell.paragraphs[0].runs:
                                    run.bold = True
                continue
            m = re.match(r"^(#{2,4}) (.*)$", line)
            if m:
                doc.add_heading(strip_md(m.group(2)), min(len(m.group(1)), 3)); i += 1; continue
            m = re.match(r"^(\s*)[-*] (.*)$", line)
            if m:
                add_inline(doc.add_paragraph(style="List Bullet" if not m.group(1) else "List Bullet 2"), m.group(2)); i += 1; continue
            m = re.match(r"^(\s*)\d+\. (.*)$", line)
            if m:
                add_inline(doc.add_paragraph(style="List Number" if not m.group(1) else "List Number 2"), m.group(2)); i += 1; continue
            add_inline(doc.add_paragraph(), line.strip()); i += 1
    doc.save(path)


def build_pdf(path, sha, date, sections):
    import markdown
    body = "".join("<h1>%s</h1>\n%s" % (t, markdown.markdown(b, extensions=["tables"])) for t, b in sections)
    html = """<!doctype html><html lang="it"><head><meta charset="utf-8"><title>KeepStore - Manuale operativo del team</title>
<style>body{font-family:Calibri,Arial,sans-serif;font-size:10pt;margin:18mm;color:#111}h1{font-size:15pt;border-bottom:1px solid #999;margin-top:18pt}
h2{font-size:12pt}h3{font-size:11pt}table{border-collapse:collapse;width:100%%;margin:6pt 0}td,th{border:1px solid #888;padding:3pt;vertical-align:top;font-size:8.5pt}
code{font-family:Consolas,monospace;font-size:9pt}.cover{font-size:20pt;font-weight:bold}</style></head><body>
<p class="cover">KeepStore - Manuale operativo del team</p>
<p>Documento <b>derivato</b> dai file Markdown del repository KeepStoreAdmin/KeepStore3.0 (la fonte vincolante resta <code>AGENTS.md</code> e la cartella <code>docs</code>).
Revisione sorgente: commit <code>%s</code> del %s.</p>%s</body></html>""" % (sha, date, body)
    edge = next((e for e in [r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe", r"C:\Program Files\Microsoft\Edge\Application\msedge.exe"] if os.path.exists(e)), None)
    if not edge:
        print("PDF saltato: Microsoft Edge non trovato"); return False
    with tempfile.TemporaryDirectory() as tmp:
        h = os.path.join(tmp, "manuale.html")
        open(h, "w", encoding="utf-8").write(html)
        prof = os.path.join(tmp, "profile")
        if os.path.exists(path):
            os.remove(path)
        # msedge.exe e un programma grafico: torna subito e stampa in un processo figlio. Si aspetta il file, poi si chiudono SOLO i processi di questo profilo temporaneo.
        subprocess.Popen([edge, "--headless=new", "--disable-gpu", "--no-first-run", "--no-pdf-header-footer", "--user-data-dir=" + prof, "--print-to-pdf=" + path,
                          "file:///" + h.replace("\\", "/")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        import time
        last, stable = -1, 0
        for _ in range(120):
            time.sleep(1)
            size = os.path.getsize(path) if os.path.exists(path) else -1
            stable = stable + 1 if size > 1000 and size == last else 0
            last = size
            if stable >= 2:
                break
        subprocess.run(["powershell", "-NoProfile", "-Command",
                        "Get-CimInstance Win32_Process -Filter \"Name='msedge.exe'\" | Where-Object { $_.CommandLine -like '*" + prof.replace("'", "''") + "*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"],
                       capture_output=True, timeout=60)
        time.sleep(1)
    return os.path.exists(path) and os.path.getsize(path) > 1000


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    sha = git("log", "-1", "--format=%H", "--", *[s[1] for s in SOURCES]) or git("rev-parse", "HEAD")
    date = git("log", "-1", "--format=%cs", sha) or datetime.date.today().isoformat()
    sections = [(t, read_source(rel, stop)) for t, rel, stop in SOURCES]
    docx_path = os.path.join(OUT_DIR, "KeepStore_Manuale_Operativo.docx")
    pdf_path = os.path.join(OUT_DIR, "KeepStore_Manuale_Operativo.pdf")
    build_docx(docx_path, sha[:12], date, sections)
    ok = build_pdf(pdf_path, sha[:12], date, sections)
    print("MANUALE docx=%s pdf=%s sha=%s" % (os.path.getsize(docx_path), (os.path.getsize(pdf_path) if ok else "NO"), sha[:12]))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
