import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const options = Object.fromEntries(Array.from({ length: (process.argv.length - 2) / 2 }, (_, i) =>
  [process.argv[2 + i * 2], process.argv[3 + i * 2]]));
assert(options["--official"], "Supply --official <Wren 0.4.0 executable>");
const official = path.resolve(options["--official"]);
const candidate = path.resolve(options["--candidate"] ?? ["main", "main.exe"]
  .map(name => path.join(root, "_build/native/debug/build/cmd/main", name)).find(existsSync) ?? "missing-moonwren-cli");
const seed = Number(options["--seed"] ?? 20261205);
let state = seed >>> 0;
function random(n) {
  state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
  return Math.floor((state / 0x100000000) * n);
}
const reports = path.join(root, ".tmp/string-semantics");
mkdirSync(reports, { recursive: true });
const directory = mkdtempSync(path.join(reports, `seed-${seed}-`));
const reportPath = path.resolve(options["--report"] ?? path.join(reports, "report.json"));
writeFileSync(reportPath, JSON.stringify({ status: "running", seed }) + "\n");
let reportWritten = false;
process.on("uncaughtExceptionMonitor", (error) => {
  if (!reportWritten) writeFileSync(reportPath, JSON.stringify({ status: "failed", seed, message: error.message }) + "\n");
});
function run(executable, args) {
  const result = spawnSync(executable, args, { encoding: "utf8", timeout: 30_000, maxBuffer: 32 * 1024 * 1024 });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${executable}: ${result.stderr}\n${result.stdout}`);
  return result.stdout.replaceAll("\r\n", "\n");
}
assert.match(run(official, ["--version"]), /0\.4\.0/);
const bytes = (s) => [...Buffer.from(s, "utf8")];
const cases = [];
function add(text, chars) { cases.push({ text, chars }); }
const tokens = ["", "A", "\0", " ", "\t", "é", "ø", "你", "他", "好", "😀", "😁", "𐍈", "ᵔ", "ᴥ", "ÿ", "߿", "ࠀ", "\uffff", "\u{10ffff}"];
for (const text of tokens) for (const chars of tokens) add(bytes(text), bytes(chars));
for (let b = 0; b < 256; b++) {
  add([b], [b]);
  add([32, b, 65, b, 32], [32, b]);
}
const edges = [0, 32, 65, 127, 128, 159, 160, 191, 192, 193, 194, 223, 224, 237, 239, 240, 244, 245, 255];
for (const a of edges) for (const b of edges) add([a, b], [b, a]);
for (let i = 0; i < Number(options["--cases"] ?? 4096); i++) {
  const text = Array.from({ length: random(16) }, () => random(256));
  const chars = Array.from({ length: random(8) }, () => random(256));
  add(text, chars);
  const left = tokens[random(tokens.length)];
  const middle = tokens[random(tokens.length)];
  const right = tokens[random(tokens.length)];
  add(bytes(left + middle + right), bytes(tokens[random(tokens.length)]));
}
// The probe is executed unchanged by both interpreters. Results contain byte
// lists, so terminals cannot hide NULs or replace invalid UTF-8 during comparison.
const prefix = `var fromBytes = Fn.new { |values|
  var result = ""
  for (value in values) result = result + String.fromByte(value)
  return result
}
var probe = Fn.new { |id, raw, trimRaw, safeSearch|
  var text = fromBytes.call(raw)
  var chars = fromBytes.call(trimRaw)
  System.print([id, "views", text.bytes.toList, text.codePoints.toList, text.count])
  System.print([id, "iteration", text.map { |v| v.bytes.toList }.toList])
  System.print([id, "trim", text.trim(chars).bytes.toList])
  System.print([id, "trimStart", text.trimStart(chars).bytes.toList])
  System.print([id, "trimEnd", text.trimEnd(chars).bytes.toList])
  System.print([id, "whitespace", text.trim().bytes.toList, text.trimStart().bytes.toList, text.trimEnd().bytes.toList])
  System.print([id, "bounds", text.startsWith(chars), text.endsWith(chars)])
  if (safeSearch) System.print([id, "search", text.contains(chars), text.indexOf(chars)])
  var map = {}
  map[text] = 42
  System.print([id, "map", map[fromBytes.call(raw)], text == fromBytes.call(raw)])
  if (safeSearch && !chars.isEmpty) {
    System.print([id, "split", text.split(chars).map { |v| v.bytes.toList }.toList])
    System.print([id, "replace", text.replace(chars, "X").bytes.toList])
  }
  if (raw.count > 0) {
    System.print([id, "slice", text[0..-1].bytes.toList, text[-1..0].bytes.toList])
    for (i in 0...raw.count) {
      System.print([id, "at", i, text[i].bytes.toList, text.codePoints[i]])
    }
  }
}
`;
let observations = 0;
const failures = [];
const allocationDependent = [];
let zeroFilledSlices = 0;
const decoder = new TextDecoder("utf-8", { fatal: true });
function validUtf8(values) {
  try { decoder.decode(new Uint8Array(values)); return true; } catch { return false; }
}
const allocatingOperations = new Set(["trim", "trimStart", "trimEnd", "whitespace", "slice", "split", "replace"]);
// The pinned VM allocates 255 search-shift entries but indexes them with bytes
// through 255. Do not execute that out-of-bounds access in the reference host.
function safeReferenceSearch({ text, chars }) {
  return chars.length === 0 || chars.length > text.length ||
    (!chars.slice(0, -1).includes(255) && !text.slice(chars.length - 1).includes(255));
}
for (let offset = 0; offset < cases.length; offset += 40) {
  const previousFailureCount = failures.length;
  const source = prefix + cases.slice(offset, offset + 40).map((entry, i) =>
    `probe.call(${offset + i}, ${JSON.stringify(entry.text)}, ${JSON.stringify(entry.chars)}, ${safeReferenceSearch(entry)})\n`).join("");
  const filename = path.join(directory, "batch.wren");
  writeFileSync(filename, source);
  const expected = run(official, [filename]);
  const actual = run(candidate, [filename]);
  const expectedLines = expected.trimEnd().split("\n");
  const actualLines = actual.trimEnd().split("\n");
  const filledA = options["--allocator-probes"] === "true"
    ? run(official, [filename, "--allocation-fill", "165"]).trimEnd().split("\n") : expectedLines;
  const filledB = options["--allocator-probes"] === "true"
    ? run(official, [filename, "--allocation-fill", "90"]).trimEnd().split("\n") : expectedLines;
  observations += expectedLines.length;
  let initialized;
  for (let line = 0; line < Math.max(expectedLines.length, actualLines.length); line++) {
    if (expectedLines[line] !== filledA[line] || expectedLines[line] !== filledB[line]) {
      const label = /^\[(\d+), ([^,]+),/.exec(expectedLines[line] ?? "");
      assert(label && allocatingOperations.has(label[2]) && !validUtf8(cases[Number(label[1])].text),
        `Unexpected allocator-dependent reference observation: ${expectedLines[line]}`);
      allocationDependent.push({ expected: expectedLines[line], filledA: filledA[line], filledB: filledB[line] });
      if (label[2] === "slice") {
        initialized ??= run(official, [filename, "--allocation-fill", "0"]).trimEnd().split("\n");
        assert.equal(actualLines[line], initialized[line], "Range length, packed bytes or initialized tail differ");
        zeroFilledSlices++;
      }
      continue;
    }
    if (expectedLines[line] !== actualLines[line]) {
      failures.push({ batch: offset, expected: expectedLines[line], actual: actualLines[line] });
    }
  }
  if (failures.length > previousFailureCount && failures.length < 200) {
    writeFileSync(path.join(directory, `failure-${offset}.wren`), source);
    writeFileSync(path.join(directory, `failure-${offset}.official.out`), expected);
    writeFileSync(path.join(directory, `failure-${offset}.moonwren.out`), actual);
  }
}
const operations = {};
const samples = {};
for (const failure of failures) {
  const operation = /^\[\d+, ([^,]+),/.exec(failure.expected ?? "")?.[1] ?? "other";
  operations[operation] = (operations[operation] ?? 0) + 1;
  samples[operation] ??= { ...failure, input: cases[Number(/^\[(\d+),/.exec(failure.expected ?? "")?.[1])] };
}
const unsafeSearchCases = cases.map((entry, id) => ({ ...entry, id })).filter((entry) => !safeReferenceSearch(entry));
if (unsafeSearchCases.length) {
  const source = prefix.slice(0, prefix.indexOf("var probe")) + unsafeSearchCases.map(({ text, chars, id }) =>
    `System.print([${id}, fromBytes.call(${JSON.stringify(text)}).indexOf(fromBytes.call(${JSON.stringify(chars)})), fromBytes.call(${JSON.stringify(text)}).contains(fromBytes.call(${JSON.stringify(chars)}))])\n`).join("");
  const filename = path.join(directory, "unsafe-reference-search.wren");
  writeFileSync(filename, source);
  const expected = unsafeSearchCases.map(({ text, chars, id }) => {
    const index = Buffer.from(text).indexOf(Buffer.from(chars));
    return `[${id}, ${index}, ${index >= 0}]`;
  }).join("\n") + "\n";
  assert.equal(run(candidate, [filename]), expected, "Raw-byte search must match the byte specification even where the reference accesses out-of-bounds memory");
}
const report = { status: failures.length ? "mismatch" : "passed", seed, cases: cases.length, observations,
  validUtf8Cases: cases.filter(({ text }) => validUtf8(text)).length,
  unsafeReferenceSearchCases: unsafeSearchCases.length,
  unsafeReferenceSearchObservations: unsafeSearchCases.length * 3,
  independentByteSearchChecks: unsafeSearchCases.length,
  comparedObservations: observations - allocationDependent.length,
  allocationDependentObservations: allocationDependent.length,
  zeroFilledSlices,
  allocationDependentSamples: allocationDependent.slice(0, 12),
  mismatchCount: failures.length, operations, samples, failures: failures.slice(0, 200) };
writeFileSync(reportPath, JSON.stringify(report, null, 2) + "\n");
reportWritten = true;
if (failures.length) {
  console.error(JSON.stringify(report.failures.slice(0, 12), null, 2));
  throw new Error(`${failures.length} string mismatches across ${cases.length} cases (${observations} observations); see .tmp/string-semantics/report.json`);
}
console.log(`Wren 0.4.0 string differential passed: ${cases.length} cases, ${report.comparedObservations} matching observations, seed ${seed}.`);
console.log(`Separately reported: ${allocationDependent.length} allocation-dependent upstream observations (not compatibility passes).`);
