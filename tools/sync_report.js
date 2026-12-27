#!/usr/bin/env node
// Whether every headset in one session reached the same state, from their session files (Core Launcher's
// console keeps one .jsonl per student):
//   node tools/sync_report.js <session folder>
// The Sim writes a "digest" line every 30 s of class time and at every scene change (scripts/foundation/sim.gd);
// two headsets that ran the same rules over the same log have the same hash at the same point.
//
const fs = require("fs");
const path = require("path");

const dir = process.argv[2];
if (!dir) {
  console.error("usage: node tools/sync_report.js <session folder>");
  process.exit(2);
}
const digests = {};   // point -> {file: hash}
for (const f of fs.readdirSync(dir).filter((n) => n.endsWith(".jsonl"))) {
  for (const raw of fs.readFileSync(path.join(dir, f), "utf8").split("\n")) {
    if (!raw.includes('"type":"digest"')) continue;
    let e;
    try { e = JSON.parse(raw); } catch { continue; }
    (digests[e.at] ??= {})[f] = e.hash;
  }
}
const points = Object.entries(digests);
const shared = points.filter(([, s]) => Object.keys(s).length > 1);
const split = shared.filter(([, s]) => new Set(Object.values(s)).size > 1);
console.log(`points compared: ${shared.length} (of ${points.length}), disagreed: ${split.length}`);
for (const [at, s] of split.slice(0, 20)) {
  const by = {};
  for (const [f, h] of Object.entries(s)) (by[h] ??= []).push(f);
  console.log(`  ${at}: ` + Object.entries(by).map(([h, fs2]) => `${h} x${fs2.length}`).join(", "));
}
process.exit(split.length ? 1 : 0);
