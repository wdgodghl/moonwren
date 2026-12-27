import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const fixtures = ["string-errors", "core-sequence-helpers", "method-body-semantics", "core-helper-inheritance", "class-metaclass-identity", "super-core-dispatch", "core-internal-methods", "class-layout-validation", "number-text-parsing", "number-format", "core-errors", "sequence-join-semantics", "sequence-any-results", "lazy-source-read-effects", "stack-range"];
let text = `///|\nfn expect_compatibility_regression(source : String, expected : Array[String]) -> Unit raise {\n  match @moonwren.run(source) {\n    @moonwren.ProgramCompleted(_, output) => assert_eq(output, expected)\n    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)\n  }\n}\n`;
for (const fixture of fixtures) {
  const source = readFileSync(resolve(root, `conformance/wren-0.4.0/${fixture}.wren`), "utf8").replaceAll("\r\n", "\n").trimEnd();
  const expected = readFileSync(resolve(root, `conformance/wren-0.4.0/${fixture}.out`), "utf8").replaceAll("\r\n", "\n").trimEnd().split("\n");
  text += `\n///|\ntest "Wren 0.4.0 frozen ${fixture} output" {\n  let source =\n${source.split("\n").map(line => `    #|${line}`).join("\n")}\n  expect_compatibility_regression(source, [\n${expected.map(line => `    ${JSON.stringify(line)},`).join("\n")}\n  ])\n}\n`;
}
const file = resolve(root, "compatibility_regression_test.mbt");
if (process.argv.includes("--update")) {
  writeFileSync(file, text);
  console.log("Updated cross-backend regression data from the frozen Wren fixtures.");
} else {
  const actual = readFileSync(file, "utf8").replaceAll("\r\n", "\n");
  for (const fixture of fixtures) {
    const title = `test "Wren 0.4.0 frozen ${fixture} output" {`;
    const start = actual.indexOf(title);
    assert.ok(start >= 0, `Missing cross-backend fixture: ${fixture}`);
    const next = actual.indexOf('\n///|', start + title.length);
    const body = actual.slice(start + title.length, next < 0 ? undefined : next);
    const source = [...body.matchAll(/^[ \t]*#\|([^\n]*)/gm)].map(match => match[1]).join("\n");
    const expectedSource = readFileSync(resolve(root, `conformance/wren-0.4.0/${fixture}.wren`), "utf8").replaceAll("\r\n", "\n").trimEnd();
    assert.ok(source === expectedSource, `Cross-backend input drifted: ${fixture}`);
    const assertions = body.slice(body.indexOf('expect_compatibility_regression(source, ['));
    const expected = [...assertions.matchAll(/"(?:[^"\\]|\\.)*"/g)].map(match => JSON.parse(match[0]));
    const frozen = readFileSync(resolve(root, `conformance/wren-0.4.0/${fixture}.out`), "utf8").replaceAll("\r\n", "\n").trimEnd().split("\n");
    assert.deepEqual(expected, frozen, `Cross-backend output drifted: ${fixture}`);
  }
  console.log("Cross-backend regression data matches all frozen inputs and outputs.");
}
