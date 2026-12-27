#!/usr/bin/env python3
"""Print the teacher's end-of-class report from session files, as a page to print (HTML).

  python3 tools/teacher_report.py <session.jsonl | a class's folder | several .jsonl files> [--html out.html]
                                  [--names names.json]

Core Launcher's Past sessions page prints the same report from the laptop (Print class report). This tool is for
a laptop-path test, or a dev console's plain files (<data>/sessions/<trip>/<session>/<player>.jsonl).

It reads what every game made from this template writes (scripts/foundation/class_report.gd, docs/teacher-report.md):
the last "teacher_report_class" line (what the class did, scene by scene) and the last "teacher_report" line per
student.
A Core Launcher file is one student's, with their first name in the file's header; a laptop-path log has every
student's, by seat, and no names (--names maps seat numbers to names for a preview, otherwise "Seat N").
"""
import glob, html, json, os, sys


def read(paths):
    klass, students = None, {}
    for path in paths:
        name = ""
        with open(path) as f:
            for i, raw in enumerate(f):
                try:
                    e = json.loads(raw)
                except ValueError:
                    continue
                if i == 0 and e.get("kind") == "header":
                    name = str(e.get("first_name") or "")
                what = e.get("type") or e.get("kind")
                if what == "teacher_report_class":
                    klass = e
                elif what == "teacher_report":
                    seat = int(e.get("seat", e.get("student_seat", 0)))
                    e["name"] = name
                    students[seat] = e
    return klass, students


def page(klass, students, names):
    esc = html.escape
    out = ["<!doctype html><meta charset=utf-8><title>Class report</title><style>",
           "body{font:15px/1.45 system-ui,sans-serif;max-width:52rem;margin:2rem auto;padding:0 1rem;color:#222}",
           "h1{font-size:1.6rem;margin:0}h2{font-size:1.1rem;margin:1.4rem 0 .3rem}.sub{color:#555}",
           ".ask{color:#2d5a3d}table{border-collapse:collapse;width:100%}td,th{border-top:1px solid #ccc;",
           "padding:.35rem .4rem;vertical-align:top;text-align:left}.note{color:#7a5a00}",
           "@media print{.student{break-inside:avoid}}</style>"]
    if klass:
        out.append(f"<h1>{esc(klass.get('title', 'Class report'))}</h1><p class=sub>{esc(klass.get('subtitle', ''))}</p>")
        for sec in klass.get("sections", []):
            out.append(f"<h2>{esc(sec.get('heading', ''))}</h2><ul>")
            out += [f"<li>{esc(l)}</li>" for l in sec.get("lines", [])]
            out.append("</ul>")
            if sec.get("ask"):
                out.append(f"<p class=ask>Ask the class: {esc(sec['ask'])}</p>")
    else:
        out.append("<h1>Class report</h1><p>No class report in these files (the class never left the first scene).</p>")
    out.append("<h2>Each student</h2><table><tr><th>Student</th><th>What they did</th><th>For the teacher</th></tr>")
    for seat in sorted(students):
        s = students[seat]
        who = s.get("name") or names.get(str(seat)) or f"Seat {seat}"
        lines = "<br>".join(esc(l) for l in s.get("lines", []))
        out.append(f"<tr class=student><td>{esc(who)}</td><td>{lines}</td><td class=note>{esc(s.get('note', ''))}</td></tr>")
    out.append("</table>")
    return "\n".join(out)


def main(argv):
    args, html_out, names = [], "", {}
    i = 0
    while i < len(argv):
        if argv[i] == "--html":
            html_out = argv[i + 1]; i += 2
        elif argv[i] == "--names":
            names = json.load(open(argv[i + 1])); i += 2
        else:
            args.append(argv[i]); i += 1
    if not args:
        print(__doc__)
        return 2
    paths = []
    for a in args:
        paths += sorted(glob.glob(os.path.join(a, "*.jsonl"))) if os.path.isdir(a) else [a]
    klass, students = read(paths)
    text = page(klass, students, names)
    if html_out:
        open(html_out, "w").write(text)
        print(f"wrote {html_out}: {len(students)} students")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
