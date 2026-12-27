# Teacher pages

Blank pages for each new game's teachers. Copy the shape, fill in every **[Fill in: ...]**, and delete the hint
lines. Keep the tone plain and warm,
with short sentences, and make them printable.

| Page | What it is | How much is already written |
| --- | --- | --- |
| [teacher-guide.md](teacher-guide.md) | The lesson in about four printed pages: what happens, what students learn, how to run it, the talk afterwards | Headings and hints only |
| [cue-cards.md](cue-cards.md) | One card per scene to keep beside the laptop | Headings and hints only |
| [curriculum-links.md](curriculum-links.md) | Where each scene meets the curriculum | Headings and hints only |
| [comfort-and-access.md](comfort-and-access.md) | What the game does for comfort, what to do if a student feels unwell, how to help a student who needs something different | Mostly written: the parts every game shares |
| [gym-day-checklist.md](gym-day-checklist.md) | The whole day, from charging headsets to collecting them | Mostly written: the Core Launcher steps every game shares |

## Printable handouts

`python3 tools/teacher_pdfs/make_pdfs.py` turns the five pages into printable PDFs for teachers (US Letter),
in `docs/teacher/pdf/<Game-Title>-<Page>.pdf`. Put your studio's name and website, and a logo if you have one, in `pdf.json`. The game's title comes from
`game.json` and the cover picture from `store/art.png`. The words on each cover, the facts line, the accent colour
and the small number tiles on the teacher guide come from [pdf.json](pdf.json). A section headed
"For the team: ..." stays out of the PDFs. It needs `pip install markdown pypdf` and Node with Playwright. Run it again
whenever a page changes: the Markdown files are the source.

A game with pages of its own (a staff guide for an arcade, say) lists them in `pdf.json`, and then only those are made:

```json
"package": "Staff Guide",
"docs": [{"file": "staff-guide.md", "label": "Staff guide", "cover": "How to run the game", "h1": "Running the game", "name": "Staff-Guide"},
         {"file": "checklist.md", "label": "Checklist", "h1": "Before each group", "name": "Checklist", "one_page": true}]
```

`"one_page": true` has no cover and smaller type, `"tight": true` keeps the cover and saves a page, and `"cover_whole": true` beside
`"docs"` shows the cover picture uncropped, for one with words on it.

Rules for these pages:

- Write for a teacher who has never used VR. No code words, no file names.
- Every fact about the subject is checked before it goes in, and every curriculum link is checked against the real
  standards. Mark anything unchecked "please check".
- Never promise a feature the game doesn't have yet.
- A student's name is only ever in Core Launcher and on the printed report.
