import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createHash } from "node:crypto";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
export const legalFiles = ["LICENSE", "NOTICE", ...readdirSync(resolve(root, "THIRD_PARTY_LICENSES"))
  .sort().map((name) => `THIRD_PARTY_LICENSES/${name}`)];
const normalize = (value) => value.replace(/\r\n/g, "\n").trim();
const originals = new Map(legalFiles.map((file) => [file, normalize(readFileSync(resolve(root, file), "utf8"))]));
assert.equal(createHash("sha256").update(originals.get("THIRD_PARTY_LICENSES/Wren-LICENSE.txt")).digest("hex"),
  "2c255187575b73db8e8aca8bdc264474567ab3b7e4757db5d3aa769052e3c55b", "Wren 0.4.0's canonical MIT notice changed");
export const webFiles = ["index.html", "style.css", "moonwren.js", "sdk.mjs", "sdk.d.ts", "worker.mjs", ...legalFiles];

export function verifyDistribution(files, { sdk = false, source = false } = {}) {
  const required = source ? legalFiles : sdk ? webFiles.filter((name) => !["index.html", "style.css"].includes(name)) : webFiles;
  for (const file of required) assert.ok(files.has(file), `Missing distributed file: ${file}`);
  const bundle = source ? "" : normalize(files.get("moonwren.js"));
  if (!source) assert.ok(bundle.startsWith("/*! MoonWren distribution licenses and notices"), "Missing JavaScript license banner");
  for (const [file, original] of originals) {
    assert.equal(normalize(files.get(file)), original, `Incomplete distributed license or notice: ${file}`);
    if (!source) assert.ok(bundle.includes(original), `JavaScript omits the complete ${file}`);
  }
  if (!sdk && !source) {
    const html = files.get("index.html");
    const pre = html.match(/<pre\s+id="wren-license"[^>]*>([\s\S]*?)<\/pre>/);
    assert.ok(pre, "The page must retain Wren's complete notice");
    const decoded = pre[1].replace(/&quot;/g, '"').replace(/&#39;|&#x27;/g, "'")
      .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
    assert.equal(normalize(decoded), originals.get("THIRD_PARTY_LICENSES/Wren-LICENSE.txt"), "Incomplete Wren license in HTML");
    for (const file of legalFiles) assert.ok(html.includes(`href="${file}"`), `Missing license link: ${file}`);
  }
}

function selfTest(files) {
  const missing = new Map(files);
  missing.delete("THIRD_PARTY_LICENSES/Wren-LICENSE.txt");
  assert.throws(() => verifyDistribution(missing), /Missing distributed file/);
  const stripped = new Map(files);
  stripped.set("moonwren.js", files.get("moonwren.js").replace(/^\/\*![\s\S]*?\*\/\s*/, ""));
  assert.throws(() => verifyDistribution(stripped), /license banner/);
  const truncated = new Map(files);
  truncated.set("THIRD_PARTY_LICENSES/Wren-LICENSE.txt", "MIT License");
  assert.throws(() => verifyDistribution(truncated), /Incomplete distributed license/);
  const emptyPage = new Map(files);
  emptyPage.set("index.html", files.get("index.html").replace(/(<pre\s+id="wren-license"[^>]*>)[\s\S]*?(<\/pre>)/, "$1MIT License$2"));
  assert.throws(() => verifyDistribution(emptyPage), /Incomplete Wren license in HTML/);
  console.log("Distribution gate rejects missing files, stripped banners, and truncated notices.");
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const sdk = args.includes("--sdk");
  const source = args.includes("--source");
  const directory = resolve(args.find((arg) => !arg.startsWith("--")) ?? "web");
  const names = source ? legalFiles : sdk ? webFiles.filter((name) => !["index.html", "style.css"].includes(name)) : webFiles;
  const files = new Map(names.map((file) => [file, readFileSync(resolve(directory, file), "utf8")]));
  verifyDistribution(files, { sdk, source });
  if (args.includes("--self-test")) selfTest(files);
  if (sdk) {
    const api = await import(pathToFileURL(resolve(directory, "sdk.mjs")));
    const result = api.evaluate('import "random" for Random\nSystem.print(40 + 2)\nSystem.print(Random.new(42).int(10))');
    assert.equal(result.ok, true);
    assert.equal(result.output[0], "42");
    assert.match(result.output[1], /^[0-9]$/);
    const unicode = api.evaluate('var s = "你好"\nvar m = {}\nm[s.trim("他")] = 42\nSystem.print(s.trim("他"))\nSystem.print(m[s])');
    assert.equal(unicode.ok, true);
    assert.deepEqual(unicode.output, ["你好", "42"]);
    const anyResults = api.evaluate('System.print([null].any { |x| x })\nSystem.print([].any(42))\nvar worker = Fiber.new { [false, null].any { |x| Fiber.yield(x) } }\nSystem.print(worker.call())\nSystem.print(worker.call(false))\nSystem.print(worker.call(null))');
    assert.equal(anyResults.ok, true);
    assert.deepEqual(anyResults.output, ["null", "false", "false", "null", "null"]);
    const lazySource = readFileSync(resolve(root, "conformance/wren-0.4.0/lazy-source-read-effects.wren"), "utf8");
    const lazyExpected = readFileSync(resolve(root, "conformance/wren-0.4.0/lazy-source-read-effects.out"), "utf8")
      .replaceAll("\r\n", "\n").trimEnd().split("\n");
    const lazyResult = api.evaluate(lazySource, { maxSteps: 1_000_000 });
    assert.equal(lazyResult.ok, true);
    assert.deepEqual(lazyResult.output, lazyExpected);
  }
  console.log(`${source ? "Source package" : sdk ? "SDK archive" : "Web distribution"} complete-license verification passed.`);
}
