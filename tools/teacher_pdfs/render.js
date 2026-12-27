// Prints HTML pages to US Letter PDFs with Chromium (Playwright), for make_pdfs.py.
//   node tools/teacher_pdfs/render.js <page.html> <out.pdf> [<page.html> <out.pdf> ...]
// The pages set their own margins with @page; backgrounds print.
const { chromium } = require("playwright");
const path = require("path");

(async () => {
  const args = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (let i = 0; i + 1 < args.length; i += 2) {
    await page.goto("file://" + path.resolve(args[i]), { waitUntil: "load" });
    await page.evaluate(() => document.fonts.ready);
    await page.pdf({ path: args[i + 1], format: "Letter", printBackground: true, preferCSSPageSize: true });
  }
  await browser.close();
})();
