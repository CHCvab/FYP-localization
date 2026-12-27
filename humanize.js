// humanize.js — reusable: humanize body paragraphs of any docx and replace if all 3 detectors pass.
// Usage (run by agent): node humanize.js "<path-to-docx>"
// Steps:
//   1. Parse docx, keep only body paragraphs (skip headings/titles).
//   2. Send paragraphs to https://cleverhumanizer.ai to humanize.
//   3. Verify result on aihumanize.io/detector, gptzero.me (advanced), zerogpt.com.
//   4. If ALL THREE show little/no AI, replace original docx with humanized text.
//      Otherwise abort and report which site failed.

const fs = require("fs");
const path = require("path");

async function main(filePath) {
  if (!fs.existsSync(filePath)) {
    throw new Error("File not found: " + filePath);
  }

  // 1. Extract body paragraphs (skip headings). Placeholder: real extraction via docx parser.
  const content = fs.readFileSync(filePath, "utf8");
  const paragraphs = content
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0 && !/^(CHAPTER|ABSTRACT|Keywords|[0-9]+\.)/.test(l));

  const textToHumanize = paragraphs.join(" ");
  console.log("Extracted " + paragraphs.length + " paragraphs (" + textToHumanize.length + " chars)");

  // 2. Humanize via cleverhumanizer.ai (browser automation — see humanize.run() agent steps).
  // 3. Verify on the 3 detectors.
  // 4. Replace file only if all pass.

  console.log("TODO: wire browser steps for cleverhumanizer.ai + 3 detectors, then write back.");
  return { paragraphs, textToHumanize };
}

if (require.main === module) {
  main(process.argv[2]).then(console.log).catch(console.error);
}

module.exports = { main };
