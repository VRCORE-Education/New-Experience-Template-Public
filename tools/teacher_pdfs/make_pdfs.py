#!/usr/bin/env python3
"""Make the teacher pages (docs/teacher/*.md) into printable PDFs.

  python3 tools/teacher_pdfs/make_pdfs.py      writes docs/teacher/pdf/<Game-Title>-<Page>.pdf

Needs: python3 with markdown and pypdf (pip install markdown pypdf), node with playwright (Chromium). The Markdown
files stay the source: change those, then run this again. The game's title comes from game.json, the cover picture is
store/art.png, and the words on the covers, the facts line, the accent colour and the teacher guide's four tiles come
from docs/teacher/pdf.json, with your studio's name, website and logos:

  "studio": "Your studio", "website": "example.com",
  "logo": "store/logo.png", "logo_white": "store/logo-white.png"     (paths from the repo's top; left out, the name is written)

The look: US Letter portrait, a cover with the key art full-bleed at the top and the title and studio on white below;
inside pages with a colour band, an eyebrow and one H1 on the first page, Outfit Bold titles and Medium body, one accent
(the game's own colour, from its key art) as a short rule under the title, and a footer with the page number.
"""
import html, json, os, re, subprocess, sys, tempfile

import markdown
from pypdf import PdfReader, PdfWriter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "docs", "teacher")
OUT = os.path.join(SRC, "pdf")
FONTS = os.path.join(ROOT, "assets", "fonts")
COVER_ART = os.path.join(ROOT, "store", "art.png")

with open(os.path.join(ROOT, "game.json")) as f:
    EXPERIENCE = json.load(f)["title"]
FILE_TITLE = re.sub(r"[^A-Za-z0-9]+", "-", EXPERIENCE).strip("-")

# The game's own words (docs/teacher/pdf.json). Anything missing falls back to these.
SETTINGS = {
    "facts": ["Grades [Fill in]", "Up to 40 students", "About one hour in the headsets"],
    "accent": "#F2B134",
    "cover_alt": EXPERIENCE + " key art",
    "tiles": [["40", "students at once, the whole gym"], ["1 hr", "in the headsets"]],
    "pages": {},
    "studio": "", "website": "", "logo": "", "logo_white": "",
}
_cfg = os.path.join(SRC, "pdf.json")
if os.path.exists(_cfg):
    with open(_cfg) as f:
        SETTINGS.update(json.load(f))
FACTS = SETTINGS["facts"]
PACKAGE = SETTINGS.get("package", "Pre Experience Package")

PAGES = [
    # file, label, cover title, first-page H1, file name
    ("teacher-guide.md", "Teacher guide", f"Everything you need for your class's {EXPERIENCE} field trip",
     f"Your gym becomes {EXPERIENCE}.", "Teacher-Guide"),
    ("cue-cards.md", "Cue cards", "One card for each scene, to keep beside you during the class",
     "What to watch for in every scene.", "Cue-Cards"),
    ("comfort-and-access.md", "Comfort and access", "Keeping every student comfortable in the headset",
     "Students walk with their own feet.", "Comfort-and-Access"),
    ("curriculum-links.md", "Curriculum links", f"Where {EXPERIENCE} meets your curriculum",
     "Where the lesson meets your curriculum.", "Curriculum-Links"),
    ("gym-day-checklist.md", "Gym-day checklist", "Getting your gym ready for a class of 40",
     "Getting your gym ready for 40 students.", "Gym-Day-Checklist"),
]
DOCS = []
for _src, _label, _cover, _h1, _name in PAGES:
    _own = SETTINGS["pages"].get(_src, {})
    DOCS.append((_src, _own.get("label", _label), _own.get("cover", _cover), _own.get("h1", _h1), _name))
# A game with pages of its own lists them in pdf.json's "docs". "one_page" has no cover and smaller type,
# and "tight" keeps its cover but sets the type a little smaller, to save a page.
ONE_PAGE = set()
TIGHT = set()
if SETTINGS.get("docs"):
    DOCS = [(d["file"], d["label"], d.get("cover", ""), d["h1"], d["name"]) for d in SETTINGS["docs"]]
    ONE_PAGE = {d["name"] for d in SETTINGS["docs"] if d.get("one_page")}
    TIGHT = {d["name"] for d in SETTINGS["docs"] if d.get("tight")}

INK, MUTED, ROYAL, CYAN, MIST, MIST_SOFT, LINE, ACCENT = (
    "#232329", "#5F6470", "#183CC8", "#009CDE", "#DAEAFA", "#EEF5FD", "#D8D8DA", SETTINGS["accent"])
SWEEP = "linear-gradient(100deg, #02061B 3%, #061752 47%, #153FCA 76%, #058ECA 100%)"


def url(path):
    return "file://" + path


def logo(key):
    """The studio's logo as a picture, or its name in words when it has none."""
    if SETTINGS[key]:
        return f'<img src="{url(os.path.join(ROOT, SETTINGS[key]))}" alt="{html.escape(SETTINGS["studio"])}">'
    return f'<b>{html.escape(SETTINGS["studio"])}</b>'


def base_css():
    return f"""
@font-face {{ font-family: Outfit; font-weight: 500; src: url('{url(os.path.join(FONTS, 'Outfit-Medium.ttf'))}'); }}
@font-face {{ font-family: Outfit; font-weight: 700; src: url('{url(os.path.join(FONTS, 'Outfit-Bold.ttf'))}'); }}
* {{ box-sizing: border-box; }}
html, body {{ margin: 0; padding: 0; }}
body {{ font-family: Outfit, sans-serif; font-weight: 500; color: {INK}; background: #fff;
       -webkit-print-color-adjust: exact; print-color-adjust: exact; }}
b, strong, h1, h2, h3, th {{ font-weight: 700; }}
"""


def cover_html(label, title):
    # "cover_whole" in pdf.json shows a 3 x 2 picture uncropped, for one with words on it, and gives the words below more room.
    whole = SETTINGS.get("cover_whole", False)
    art, h1_size = (8.5 * 2 / 3, 32) if whole else (7.6, 24)
    facts = "".join(f"<div class=fact>{html.escape(f)}</div>" for f in FACTS)
    return f"""<!doctype html><meta charset=utf-8><style>{base_css()}
@page {{ size: 8.5in 11in; margin: 0; }}
.page {{ width: 8.5in; height: 11in; position: relative; overflow: hidden; }}
.art {{ position: absolute; left: 0; top: 0; width: 8.5in; height: {art:.3f}in;
       background: url('{url(COVER_ART)}') center / cover no-repeat; }}
.sweepline {{ position: absolute; left: 0; top: {art:.3f}in; width: 8.5in; height: 0.06in; background: {SWEEP}; }}
.tag {{ position: absolute; left: 0.5in; top: 0.45in; background: {ROYAL}; color: #fff; font-weight: 700; font-size: 8pt;
       letter-spacing: 0.1em; text-transform: uppercase; padding: 0.07in 0.14in; border-radius: 5px; }}
.below {{ position: absolute; left: 0.75in; right: 0.75in; top: {art + (0.75 if whole else 0.35):.3f}in; bottom: 0.5in; }}
.eyebrow {{ color: {ROYAL}; font-weight: 700; font-size: 8.5pt; letter-spacing: 0.1em; text-transform: uppercase; }}
h1 {{ font-size: {h1_size}pt; line-height: 1.08; letter-spacing: -0.035em; margin: 0.08in 0 0.14in; text-wrap: balance; }}
.facts {{ display: flex; gap: 0.3in; font-size: 10pt; color: {MUTED}; }}
.foot {{ position: absolute; left: 0; right: 0; bottom: 0; border-top: 1px solid {LINE}; padding-top: 0.16in;
        display: flex; justify-content: space-between; align-items: flex-end; }}
.foot img {{ height: 0.42in; display: block; }}
.sig {{ text-align: right; font-size: 8.5pt; color: {MUTED}; line-height: 1.5; }}
.sig b {{ color: {INK}; }}
</style>
<div class=page>
  <div class=art role=img aria-label="{html.escape(SETTINGS['cover_alt'])}"></div>
  <div class=tag>{PACKAGE}</div>
  <div class=sweepline></div>
  <div class=below>
    <div class=eyebrow>{html.escape(label)}</div>
    <h1>{html.escape(title)}</h1>
    <div class=facts>{facts}</div>
    <div class=foot>
      {logo("logo")}
      <div class=sig><b>{html.escape(SETTINGS["website"])}</b></div>
    </div>
  </div>
</div>"""


COMPACT = """
@page { margin: 0.98in 0.5in 0.62in 0.5in; }
body { font-size: 9.8pt; line-height: 1.4; }
h1 { font-size: 22pt; margin: 0.03in 0 0.06in; }
.rule { margin-bottom: 0.09in; }
h2 { font-size: 12.5pt; margin: 0.13in 0 0.04in; }
p { margin-bottom: 0.05in; }
.lead p, .lead p:first-child { font-size: 10pt; color: %s; }
ul > li, ol > li { margin-bottom: 0.02in; }
table { font-size: 9.2pt; line-height: 1.32; margin: 0.03in 0 0.07in; }
td, th { padding: 0.035in 0.08in; }
.side { float: right; width: 2.45in; margin: 0.03in 0 0.08in 0.25in; border-radius: 8px; }
""" % INK


def body_html(label, h1, md_text, name):
    # a page without a cover has the game's picture at its top right instead
    side_art = f'<img class=side src="{url(COVER_ART)}" alt="{html.escape(SETTINGS["cover_alt"])}">' if name in ONE_PAGE else ""
    # The file's own title goes; the eyebrow and H1 replace it. Links to other files become their words.
    md_text = re.sub(r"^# .*\n", "", md_text, count=1)
    names = {"teacher-guide.md": "the teacher guide", "cue-cards.md": "the cue cards",
             "comfort-and-access.md": "the comfort and access guide", "curriculum-links.md": "the curriculum links",
             "gym-day-checklist.md": "the gym-day checklist"}
    md_text = re.sub(r"\[([^\]]+)\]\(([^)]+\.md)\)",
                     lambda m: names.get(m.group(1), m.group(1)) if m.group(1).endswith(".md") else m.group(1), md_text)
    # notes meant for the game's own team stay in the Markdown only
    md_text = re.sub(r"^## For the team: .*?(?=^## |\Z)", "", md_text, flags=re.M | re.S)
    md_text = re.sub(r"^  (\d+\. )", r"    \1", md_text, flags=re.M)  # Python-Markdown nests lists at 4 spaces
    md_text = md_text.replace(" · printable, about four pages", "")
    body = markdown.markdown(md_text, extensions=["tables", "sane_lists"])
    # tick boxes
    body = re.sub(r"<li>\s*\[ \]\s*", '<li class=tick><span class=box></span>', body)
    body = re.sub(r"<ul>\s*<li class=tick>", '<ul class=ticks><li class=tick>', body)
    # the opening paragraphs before the first section are the lead
    first_h2 = body.find("<h2")
    lead, rest = (body[:first_h2], body[first_h2:]) if first_h2 > 0 else ("", body)
    if name == "Teacher-Guide" and SETTINGS["tiles"]:
        tiles = "".join(f"<div class=tile><b>{html.escape(str(n))}</b><span>{html.escape(t)}</span></div>"
                        for n, t in SETTINGS["tiles"])
        lead += f"<div class=tiles style='grid-template-columns: repeat({len(SETTINGS['tiles'])}, 1fr)'>{tiles}</div>"
    if name == "Cue-Cards":
        parts = re.split(r"(?=<h2)", rest)
        rest = "".join(f"<section class=card>{p}</section>" if p.startswith("<h2") else p for p in parts)
    else:
        parts = re.split(r"(?=<h2)", rest)
        rest = "".join(f"<section class=sec>{p}</section>" if p.startswith("<h2") else p for p in parts)
    return f"""<!doctype html><meta charset=utf-8><style>{base_css()}
@page {{ size: 8.5in 11in; margin: 1.15in 0.5in 0.8in 0.5in; }}
body {{ font-size: 10.5pt; line-height: 1.45; }}
.eyebrow {{ color: {ROYAL}; font-weight: 700; font-size: 8.5pt; letter-spacing: 0.1em; text-transform: uppercase; }}
h1 {{ font-size: 28pt; line-height: 1.05; letter-spacing: -0.035em; margin: 0.06in 0 0.1in; text-wrap: balance; }}
.rule {{ width: 0.6in; height: 4px; border-radius: 2px; background: {ACCENT}; margin: 0 0 0.16in; }}
h2 {{ font-size: 16pt; line-height: 1.2; letter-spacing: -0.02em; margin: 0.26in 0 0.08in; break-after: avoid; }}
h3 {{ font-size: 12pt; margin: 0.16in 0 0.05in; break-after: avoid; }}
p {{ margin: 0 0 0.09in; }}
.lead p {{ font-size: 11.5pt; color: {INK}; }}
.lead p:first-child {{ color: {MUTED}; font-size: 10pt; }}
a {{ color: {ROYAL}; text-decoration: none; }}
code {{ font-family: Outfit, sans-serif; font-weight: 700; }}
ul, ol {{ margin: 0 0 0.1in; padding-left: 0.22in; }}
ul {{ list-style: none; padding-left: 0.2in; }}
ul > li {{ position: relative; margin: 0 0 0.04in; }}
ul > li::before {{ content: ""; position: absolute; left: -0.16in; top: 0.58em; width: 6px; height: 6px;
                  border-radius: 50%; background: {CYAN}; }}
ol > li {{ margin: 0 0 0.04in; }}
ol > li::marker {{ color: {ROYAL}; font-weight: 700; }}
ul.ticks {{ padding-left: 0; }}
ul.ticks > li {{ padding-left: 0.3in; min-height: 0.2in; padding-bottom: 0.05in; border-bottom: 1px solid {LINE};
                 margin-bottom: 0.06in; break-inside: avoid; }}
ul.ticks > li::before {{ display: none; }}
.box {{ position: absolute; left: 0.02in; top: 0.04in; width: 0.15in; height: 0.15in; border: 1.4px solid {INK};
        border-radius: 3px; }}
ul.ticks ol, ul.ticks ul {{ margin-top: 0.04in; }}
table {{ width: 100%; border-collapse: collapse; margin: 0.06in 0 0.14in; font-size: 9.5pt; line-height: 1.35; }}
th {{ background: {MIST_SOFT}; color: {ROYAL}; font-size: 7.5pt; letter-spacing: 0.08em; text-transform: uppercase;
      text-align: left; padding: 0.06in 0.08in; }}
td {{ border-top: 1px solid {LINE}; padding: 0.06in 0.08in; vertical-align: top; }}
tr {{ break-inside: avoid; }}
p:has(+ table), p:has(+ ul), h2 + p:has(+ table) {{ break-after: avoid; }}
thead {{ display: table-header-group; }}
.tiles {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 0.1in; margin: 0.14in 0 0.06in; }}
.tile {{ background: {MIST_SOFT}; border-radius: 10px; padding: 0.12in 0.13in; }}
.tile b {{ display: block; font-size: 17pt; letter-spacing: -0.02em; line-height: 1.1; }}
.tile span {{ display: block; font-size: 8.5pt; color: {MUTED}; line-height: 1.3; margin-top: 0.04in; }}
.card {{ border: 1px solid {LINE}; border-radius: 12px; padding: 0.04in 0.2in 0.1in; margin: 0 0 0.16in;
         break-inside: avoid; }}
.card h2 {{ margin-top: 0.14in; }}
.card ul {{ margin-bottom: 0.04in; }}
{COMPACT if name in ONE_PAGE | TIGHT else ""}
</style>
{side_art}<div class=eyebrow>{EXPERIENCE} · {html.escape(label)}</div>
<h1>{html.escape(h1)}</h1>
<div class=rule></div>
<div class=lead>{lead}</div>
{rest}"""


def chrome_html(label, pages, first=2):
    """The header band and footer for each inside page, numbered from 2 (the cover is page 1)."""
    out = []
    for n in range(first, pages + first):
        out.append(f"""<div class=page>
  <div class=band>{logo("logo_white")}
    <span>{PACKAGE}</span></div>
  <div class=mist></div>
  <div class=foot><span><b>{EXPERIENCE}</b> · {html.escape(label)} · {n}</span><span>{html.escape(SETTINGS["website"])}</span></div>
</div>""")
    return f"""<!doctype html><meta charset=utf-8><style>{base_css()}
@page {{ size: 8.5in 11in; margin: 0; }}
body {{ background: transparent; }}
.page {{ width: 8.5in; height: 11in; position: relative; break-after: page; }}
.band {{ position: absolute; left: 0; top: 0; width: 8.5in; height: 0.67in; background: {SWEEP};
        display: flex; align-items: center; justify-content: space-between; padding: 0 0.5in; }}
.band img {{ height: 0.3in; display: block; }}
.band b {{ color: #fff; font-size: 11pt; }}
.band span {{ color: #fff; font-weight: 700; font-size: 7.5pt; letter-spacing: 0.1em; text-transform: uppercase; }}
.mist {{ position: absolute; left: 0; top: 0.67in; width: 8.5in; height: 0.125in; background: {MIST}; }}
.foot {{ position: absolute; left: 0.5in; right: 0.5in; bottom: 0.33in; border-top: 1px solid {LINE}; padding-top: 0.07in;
        display: flex; justify-content: space-between; font-size: 8.5pt; color: {MUTED}; }}
.foot b {{ color: {INK}; }}
</style>{''.join(out)}"""


def render(pairs):
    args = []
    for h, p in pairs:
        args += [h, p]
    subprocess.run(["node", os.path.join(HERE, "render.js")] + args, check=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    tmp = tempfile.mkdtemp()
    jobs = []
    for src, label, cover_title, h1, name in DOCS:
        with open(os.path.join(SRC, src)) as f:
            md_text = f.read()
        c, b = os.path.join(tmp, name + "-cover.html"), os.path.join(tmp, name + "-body.html")
        open(c, "w").write(cover_html(label, cover_title))
        open(b, "w").write(body_html(label, h1, md_text, name))
        jobs.append((name, label, c, b))
    render([(c, c + ".pdf") for _, _, c, _ in jobs] + [(b, b + ".pdf") for _, _, _, b in jobs])
    chrome = []
    for name, label, c, b in jobs:
        n = len(PdfReader(b + ".pdf").pages)
        h = os.path.join(tmp, name + "-chrome.html")
        open(h, "w").write(chrome_html(label, n, 1 if name in ONE_PAGE else 2))
        chrome.append((h, h + ".pdf"))
    render(chrome)
    for (name, label, c, b), (_, chrome_pdf) in zip(jobs, chrome):
        w = PdfWriter()
        if name not in ONE_PAGE:
            w.append(c + ".pdf")
        body = PdfReader(b + ".pdf")
        over = PdfReader(chrome_pdf)
        for i, page in enumerate(body.pages):
            page.merge_page(over.pages[i])
            w.add_page(page)
        w.add_metadata({"/Title": f"{EXPERIENCE}: {label}", "/Author": SETTINGS["studio"]})
        out = os.path.join(OUT, f"{FILE_TITLE}-{name}.pdf")
        with open(out, "wb") as f:
            w.write(f)
        print(f"{out}: {len(w.pages)} pages")


if __name__ == "__main__":
    sys.exit(main())
