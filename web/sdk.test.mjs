import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { MoonWren, evaluate, runText, version } from "./sdk.mjs";

assert.match(version, /^0\./);
assert.deepEqual(evaluate("System.print(40 + 2)\n"), {
  ok: true,
  value: "42",
  output: ["42"],
  diagnostics: [],
});
assert.match(runText("1 + 2\n"), /=> 3$/);
assert.equal(new MoonWren({ maxSteps: 1 }).evaluate("while (true) {}\n").ok, false);
assert.throws(() => evaluate(42), /string/);
const unicode = evaluate(`var original = "你好"
var values = {}
values[original.trim("他")] = 42
System.print(original.trim("他").bytes.toList)
System.print(original.trimStart("他") == original)
System.print(original.trimEnd("他") == original)
System.print(values[original])
`);
assert.equal(unicode.ok, true);
assert.deepEqual(unicode.output, ["[228, 189, 160, 229, 165, 189]", "true", "true", "42"]);
const anyResults = evaluate(`System.print([null].any { |x| x })
System.print([false, null].any { |x| x } == null)
System.print([].any(42))
var worker = Fiber.new { [false, null].any { |x| Fiber.yield(x) } }
System.print(worker.call())
System.print(worker.call(false))
System.print(worker.call(null))
`);
assert.equal(anyResults.ok, true);
assert.deepEqual(anyResults.output, ["null", "true", "false", "false", "null", "null"]);
const lazySource = readFileSync(new URL("../conformance/wren-0.4.0/lazy-source-read-effects.wren", import.meta.url), "utf8");
const lazyExpected = readFileSync(new URL("../conformance/wren-0.4.0/lazy-source-read-effects.out", import.meta.url), "utf8")
  .replaceAll("\r\n", "\n").trimEnd().split("\n");
const lazyResult = evaluate(lazySource, { maxSteps: 1_000_000 });
assert.equal(lazyResult.ok, true);
assert.deepEqual(lazyResult.output, lazyExpected);
console.log("MoonWren browser/Node SDK smoke tests passed");
