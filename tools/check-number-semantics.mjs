import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const options = Object.fromEntries(Array.from({ length: (process.argv.length - 2) / 2 }, (_, i) =>
  [process.argv[2 + i * 2], process.argv[3 + i * 2]]));
assert(options["--official"], "Supply a Wren 0.4.0 reference built with WREN_NAN_TAGGING=0");
const official = path.resolve(options["--official"]);
const candidate = path.resolve(options["--candidate"] ?? ["main", "main.exe"]
  .map(name => path.join(root, "_build/native/debug/build/cmd/main", name)).find(existsSync) ?? "missing-cli");
const seed = Number(options["--seed"] ?? 20261205);
let state = seed >>> 0;
function random(n) {
  state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
  return Math.floor(state / 0x100000000 * n);
}
const directory = path.join(root, ".tmp/number-semantics");
mkdirSync(directory, { recursive: true });
const report = path.join(directory, "report.json");
writeFileSync(report, JSON.stringify({ status: "running", seed }) + "\n");
let finished = false;
process.on("uncaughtExceptionMonitor", error => {
  if (!finished) writeFileSync(report, JSON.stringify({ status: "failed", seed, message: error.message }) + "\n");
});
const cases = ["", " ", "\t\n\r\v\f", "-0", "+0", "0x", "0x0", "0x10", "0X1.8P+2", "0x.8", "0x1.",
  "nan", "NAN()", "-nan(payload_123)", "nan(1-2)", "inf", "-INFINITY", "+Infinity", "infinite", "inf\0", "1\0", " 1 ",
  "\u00a01", "1\u00a0", "1e999x", "1e-999x", "0e999", "0x0p99999", "0x1p-1074", "0x1p-1075", "0x3p-1075",
  "0x0.fffffffffffff8p-1022", "0x1.fffffffffffffp1023", "0x1.fffffffffffff8p1023",
  "2.2250738585072014e-308", "2.2250738585072013e-308", "4.9406564584124654e-324", "1e-999", ".5", "1.", "+", "-", ".", "1e+", "0x1p+", "0x1e2"];
const hex = "0123456789abcdef";
for (let i = 0; i < Number(options["--cases"] ?? 4096); i++) {
  const isHex = random(2) === 0;
  const digits = Array.from({ length: 1 + random(80) }, () => isHex ? hex[random(16)] : String(random(10))).join("");
  const point = random(digits.length + 1);
  const exponent = random(2400) - 1200;
  cases.push(`${random(2) ? "-" : "+"}${isHex ? "0x" : ""}${digits.slice(0, point)}.${digits.slice(point)}${isHex ? "p" : "e"}${exponent}${random(16) === 0 ? "x" : ""}`);
}
// Decode every finite binary64 value to two exact integer chunks and its
// exponent. Decimal toString alone could hide a one-bit rounding difference.
const prelude = `
var describe = Fn.new { |value|
  if (!(value is Num)) return value.toString
  if (value.isNan) return "nan"
  if (value.isInfinity) return value.toString
  if (value == 0) return "%(1 / value)|%(value)"
  var sign = value < 0
  var n = value.abs
  var exponent = 0
  while (n >= 2) {
    n = n / 2
    exponent = exponent + 1
  }
  while (n < 1) {
    n = n * 2
    exponent = exponent - 1
  }
  var high = (n * 67108864).floor
  var low = ((n * 67108864 - high) * 67108864).floor
  return "%(sign):%(exponent):%(high):%(low)|%(value)"
}
`;
function quote(s) {
  return '"' + [...Buffer.from(s)].map(b => `\\x${b.toString(16).padStart(2, "0")}`).join("") + '"';
}
function run(executable, file) {
  const result = spawnSync(executable, [file], { encoding: "utf8", timeout: 120000, maxBuffer: 16 * 1024 * 1024 });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${executable}: ${result.stderr}\n${result.stdout}`);
  return result.stdout.replaceAll("\r\n", "\n").trimEnd().split("\n");
}
let observations = 0;
const mismatches = [];
for (let start = 0; start < cases.length; start += 64) {
  const batch = cases.slice(start, start + 64);
  const file = path.join(directory, `seed-${seed}-${start}.wren`);
  writeFileSync(file, prelude + batch.map(s => `System.print(describe.call(Fiber.new { Num.fromString(${quote(s)}) }.try()))`).join("\n") + "\n");
  const expected = run(official, file);
  const actual = run(candidate, file);
  assert.equal(expected.length, batch.length);
  assert.equal(actual.length, batch.length);
  for (let i = 0; i < batch.length; i++) {
    if (actual[i] !== expected[i]) mismatches.push({ index: start + i, input: batch[i], expected: expected[i], actual: actual[i] });
  }
  observations += batch.length;
}
finished = true;
writeFileSync(report, JSON.stringify({ status: mismatches.length ? "failed" : "passed", seed, cases: cases.length, observations, mismatchCount: mismatches.length, mismatches, referenceNanTagging: false }, null, 2) + "\n");
assert.equal(mismatches.length, 0, JSON.stringify(mismatches.slice(0, 30), null, 2));
console.log(`Number differential passed: ${observations} exact observations (seed ${seed}).`);
