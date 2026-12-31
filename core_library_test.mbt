///|
fn expect_core_output(source : String, expected : Array[String]) -> Unit raise {
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, expected)
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
test "expression API preserves raw bytes in collection formatting and join" {
  for
    (source, expected) in [
      ("[String.fromByte(255)].toString", [91, 255, 93]),
      (
        "MapEntry.new(String.fromByte(255), String.fromByte(254)).toString",
        [255, 58, 254],
      ),
      (
        "[String.fromByte(255), String.fromByte(254)].join(String.fromByte(0))",
        [255, 0, 254],
      ),
      (
        "{String.fromByte(255): String.fromByte(254)}.toString",
        [123, 255, 58, 32, 254, 125],
      ),
    ] {
    match @moonwren.evaluate(source) {
      @moonwren.EvaluationSucceeded(@moonwren.RawStringValue(bytes)) =>
        assert_eq(bytes, expected)
      @moonwren.EvaluationSucceeded(_) => fail("raw String expected")
      @moonwren.EvaluationFailed(issue) => fail(issue.message)
    }
  }
}

///|
test "core class objects expose names supertypes and constructors" {
  let source = "var list = List.new()\n" +
    "var map = Map.new()\n" +
    "System.print(List.name)\n" +
    "System.print(List.supertype.name)\n" +
    "System.print(list is List)\n" +
    "System.print(list is Sequence)\n" +
    "System.print(map is Map)\n" +
    "System.print(42 is Num)\n" +
    "System.print(Num.type.name)\n"
  expect_core_output(source, [
    "List", "Sequence", "true", "true", "true", "true", "Num metaclass",
  ])
}

///|
test "raw multiline strings trim delimiter-only lines" {
  let source = "var value = \"\"\"   \n" +
    "raw [\\] text\n" +
    "      \"\"\"\n" +
    "System.print(value)\n"
  expect_core_output(source, ["raw [\\] text"])
}

///|
test "runtime class and method attributes preserve groups and duplicates" {
  let source = "#!tag\n" +
    "#!group(key=first, key=second)\n" +
    "class Tagged {\n" +
    "  #!route = api\n" +
    "  call(value) { value }\n" +
    "}\n" +
    "System.print(Tagged.attributes.self[null][\"tag\"])\n" +
    "System.print(Tagged.attributes.self[\"group\"][\"key\"])\n" +
    "System.print(Tagged.attributes.methods[\"call(_)\"][null][\"route\"])\n"
  expect_core_output(source, ["[null]", "[first, second]", "[api]"])
}

///|
test "number bitwise operators retain all unsigned 32 bits" {
  let source = "System.print(0xffffffff & 0xffffffff)\n" +
    "System.print(0xaaaaaaaa ^ 0x55555555)\n" +
    "System.print(~0x7fffffff)\n"
  expect_core_output(source, ["4294967295", "4294967295", "2147483648"])
}

///|
test "List.filled and Object.same preserve reference identity" {
  let source = "var list = List.filled(3, 7)\n" +
    "System.print(list)\n" +
    "System.print(Object.same(list, list))\n" +
    "System.print(Object.same(list, List.filled(3, 7)))\n"
  expect_core_output(source, ["[7, 7, 7]", "true", "false"])
}

///|
test "Fn.new identity and arity getters are available" {
  let source = "var original = Fn.new { |a, b| a + b }\n" +
    "var copied = Fn.new(original)\n" +
    "System.print(copied.arity)\n" +
    "System.print(Object.same(original, copied))\n" +
    "copied.call(20, 22)\n"
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(value, output) => {
      assert_eq(value, @moonwren.Value::number(42.0))
      assert_eq(output, ["2", "true"])
    }
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
test "Num getters and methods cover common mathematics" {
  let source = "System.print((-3.2).abs)\n" +
    "System.print((-3.2).ceil)\n" +
    "System.print((-3.2).floor)\n" +
    "System.print((-3.2).fraction)\n" +
    "System.print(9.sqrt)\n" +
    "System.print(2.pow(5))\n" +
    "System.print(12.clamp(0, 10))\n" +
    "System.print(2.5.isInteger)\n" +
    "System.print(3.isInteger)\n"
  expect_core_output(source, [
    "3.2", "-3", "-4", "-0.2", "3", "32", "10", "false", "true",
  ])
}

///|
test "Num.fromString accepts decimals and rejects malformed input" {
  let source = "System.print(Num.fromString(\"-12.5e2\"))\n" +
    "System.print(Num.fromString(\"not a number\"))\n" +
    "System.print(Num.maxSafeInteger)\n"
  expect_core_output(source, ["-1250", "null", "9.007199254741e+15"])
}

///|
test "String search uses byte indexes and ASCII trim overloads work" {
  let source = "System.print(\"  moon  \".trim())\n" +
    "System.print(\"xxmoonxy\".trim(\"xy\"))\n" +
    "System.print(\"banana\".indexOf(\"na\"))\n" +
    "System.print(\"banana\".indexOf(\"na\", 3))\n" +
    "System.print(\"banana\".indexOf(\"ba\", -6))\n"
  expect_core_output(source, ["moon", "moon", "2", "4", "0"])
}

///|
test "Unicode trim preserves distinct code points and original Map keys" {
  let source = "for (pair in [[\"你好\", \"他\"], [\"é\", \"ø\"], [\"😀\", \"😁\"], [\"你\", \"ࠀ\"]]) {\n" +
    "  var original = pair[0]\n" +
    "  for (result in [original.trim(pair[1]), original.trimStart(pair[1]), original.trimEnd(pair[1])]) {\n" +
    "    var values = {}\n" +
    "    values[result] = 42\n" +
    "    System.print(result == original)\n" +
    "    System.print(values[original])\n" +
    "  }\n" +
    "}\n"
  let expected : Array[String] = []
  for _ in 0..<12 {
    expected.push("true")
    expected.push("42")
  }
  expect_core_output(source, expected)
}

///|
test "Unicode trim removes complete code points at either edge" {
  let source = "var text = \"你你A好好\"\n" +
    "System.print(text.trim(\"你好\"))\n" +
    "System.print(text.trimStart(\"你好\"))\n" +
    "System.print(text.trimEnd(\"你好\"))\n" +
    "System.print(\"😀éAé😀\".trim(\"é😀\"))\n" +
    "System.print(\"你好\".trim(\"\"))\n" +
    "System.print(\"你好\".trim(\"你好\").bytes.toList)\n" +
    "System.print(\" 你好 \".trim())\n"
  expect_core_output(source, [
    "A", "A好好", "你你A", "A", "你好", "[]", "你好",
  ])
}

///|
test "String iteration skips orphan continuation bytes like Wren" {
  let source = "var text = \"A\" + String.fromByte(128) + String.fromByte(129) + \"B\"\n" +
    "System.print(text.bytes.toList)\n" +
    "System.print(text.count)\n" +
    "System.print(text.codePoints.toList)\n" +
    "System.print(text.map { |v| v.bytes.toList }.toList)\n" +
    "System.print(text.codePoints[1])\n" +
    "System.print(text[1].bytes.toList)\n" +
    "System.print(text[0..-1].bytes.toList)\n" +
    "System.print(text.trim(\"\").bytes.toList)\n"
  expect_core_output(source, [
    "[65, 128, 129, 66]", "2", "[65, 66]", "[[65], [66]]", "-1", "[128]", "[65, 66]",
    "[65, 66]",
  ])
}

///|
test "String code point views retain Wren structural decoding" {
  let source = "var overlong = String.fromByte(192) + String.fromByte(160)\n" +
    "System.print(overlong.bytes.toList)\n" +
    "System.print(overlong.codePoints.toList)\n" +
    "System.print(overlong[0].bytes.toList)\n" +
    "for (point in [55296, 57343, 1114111]) {\n" +
    "  var text = String.fromCodePoint(point)\n" +
    "  System.print(text.bytes.toList)\n" +
    "  System.print(text.codePoints.toList)\n" +
    "  var values = {}\n" +
    "  values[text] = 42\n" +
    "  System.print(values[String.fromCodePoint(point)])\n" +
    "}\n"
  expect_core_output(source, [
    "[192, 160]", "[32]", "[32]", "[237, 160, 128]", "[55296]", "42", "[237, 191, 191]",
    "[57343]", "42", "[244, 143, 191, 191]", "[1114111]", "42",
  ])
}

///|
test "String split and replacement use code point aware byte slices" {
  let source = "var text = \"AéB\"\n" +
    "var separator = String.fromByte(169)\n" +
    "System.print(text.split(separator).map { |v| v.bytes.toList }.toList)\n" +
    "System.print(text.replace(separator, \"X\").bytes.toList)\n" +
    "System.print(text[2..0].bytes.toList)\n" +
    "System.print(text[1..1].bytes.toList)\n"
  expect_core_output(source, [
    "[[65, 195, 169], [66]]", "[65, 195, 169, 88, 66]", "[195, 169, 65]", "[195, 169]",
  ])
}

///|
test "Map views reflect replacement removal and clearing with correct types" {
  let source = "var map = {\"a\": 1}\n" +
    "var keys = map.keys\n" +
    "var values = map.values\n" +
    "map[\"a\"] = 42\n" +
    "map[\"b\"] = 2\n" +
    "System.print(keys.count)\n" +
    "System.print(values.contains(42))\n" +
    "System.print(keys.type.name)\n" +
    "System.print(values.type.name)\n" +
    "System.print(keys is MapKeySequence)\n" +
    "System.print(values is MapValueSequence)\n" +
    "map.remove(\"b\")\n" +
    "System.print(keys.count)\n" +
    "map.clear()\n" +
    "System.print(keys.count)\n" +
    "System.print(values.count)\n"
  expect_core_output(source, [
    "2", "true", "MapKeySequence", "MapValueSequence", "true", "true", "1", "0",
    "0",
  ])
}

///|
test "String range based operations preserve surrogate encodings" {
  let source = "var text = \"A\" + String.fromCodePoint(55317) + \"B\"\n" +
    "System.print(text[0..-1].bytes.toList)\n" +
    "System.print(text[-1..0].bytes.toList)\n" +
    "System.print(text.trim(\"x\").bytes.toList)\n" +
    "System.print(text.trimStart(\"x\").bytes.toList)\n" +
    "System.print(text.trimEnd(\"x\").bytes.toList)\n" +
    "System.print(text.split(\"x\")[0].bytes.toList)\n" +
    "System.print(text.replace(\"x\", \"y\").bytes.toList)\n"
  expect_core_output(source, [
    "[65, 237, 160, 149, 66]", "[66, 237, 160, 149, 65]", "[65, 237, 160, 149, 66]",
    "[65, 237, 160, 149, 66]", "[65, 237, 160, 149, 66]", "[65, 237, 160, 149, 66]",
    "[65, 237, 160, 149, 66]",
  ])
}

///|
test "String byte and code point views are iterable" {
  let source = "System.print(\"Aé\".bytes.toList)\n" +
    "System.print(\"Aé\".codePoints.toList)\n" +
    "System.print(String.fromCodePoint(9731))\n" +
    "System.print(String.fromByte(65))\n"
  expect_core_output(source, ["[65, 195, 169]", "[65, 233]", "☃", "A"])
}

///|
test "String indexes and search use Wren UTF-8 byte offsets" {
  let source = "var text = \"Aé𐍈\"\n" +
    "System.print(text.count)\n" +
    "System.print(text.bytes.count)\n" +
    "System.print(text.indexOf(\"𐍈\"))\n" +
    "System.print(text[1])\n" +
    "System.print(text.codePoints[2])\n"
  expect_core_output(source, ["3", "7", "3", "é", "-1"])
}

///|
test "String.fromByte preserves invalid UTF-8 bytes" {
  let source = "var raw = String.fromByte(255)\n" +
    "System.print(raw.count)\n" +
    "System.print(raw.bytes[0])\n" +
    "System.print(raw.codePoints[0])\n"
  expect_core_output(source, ["1", "255", "-1"])
}

///|
test "mixed valid and invalid String bytes share complete operations" {
  let source = "var invalid = String.fromByte(255)\n" +
    "var mixed = \"A\" + invalid + \"é\"\n" +
    "System.print(mixed.count)\n" +
    "System.print(mixed.bytes.toList)\n" +
    "System.print(mixed.codePoints.toList)\n" +
    "System.print(mixed[1..3].bytes.toList)\n" +
    "System.print(mixed[3..1].bytes.toList)\n" +
    "System.print(mixed.contains(invalid))\n" +
    "System.print(mixed.indexOf(\"é\"))\n" +
    "System.print(mixed.replace(invalid, \"?\").bytes.toList)\n"
  expect_core_output(source, [
    "3", "[65, 255, 195, 169]", "[65, -1, 233]", "[195, 169, 0]", "[195, 169, 0]",
    "true", "2", "[65, 63, 195, 169]",
  ])
}

///|
test "malformed ranges retain declared widths and pack valid characters first" {
  let source =
    #|var bad = String.fromByte(192)
    #|var mixed = bad + "A" + String.fromByte(240)
    #|System.print(bad[0..0].bytes.count)
    #|System.print(mixed[0..-1].bytes.toList)
    #|System.print(mixed[-1..0].bytes.toList)
    #|System.print(mixed.bytes.toList)
  expect_core_output(source, [
    "2", "[65, 0, 0, 0, 0, 0, 0]", "[65, 0, 0, 0, 0, 0, 0]", "[192, 65, 240]",
  ])
}

///|
test "raw 0xff search and replacement have deterministic byte semantics" {
  let source =
    #|var raw = String.fromByte(255)
    #|var text = "A" + raw + raw + "B"
    #|System.print(text.indexOf("B"))
    #|System.print(text.contains("Z"))
    #|System.print(text.indexOf(raw + "B"))
    #|System.print(text.replace(raw, "X").bytes.toList)
    #|System.print(text.replace(raw + raw, "X").bytes.toList)
    #|System.print(("é" + raw + "B").indexOf(raw + "B"))
    #|System.print(("A" + raw + "B").replace("Z", "X").bytes.toList)
    #|System.print("AA".replace("A", raw).bytes.toList)
    #|System.print(text.bytes.toList)
  expect_core_output(source, [
    "3", "false", "2", "[65, 88, 88, 66]", "[65, 88, 66]", "2", "[65, 66, 0]", "[255, 255]",
    "[65, 255, 255, 66]",
  ])
}

///|
test "byte-identical Strings compare and hash as the same Map key" {
  let source = "var left = String.fromByte(255) + \"A\"\n" +
    "var right = String.fromByte(255) + String.fromByte(65)\n" +
    "var values = {}\n" +
    "values[left] = 42\n" +
    "System.print(left == right)\n" +
    "System.print(Object.same(left, right))\n" +
    "System.print(values[right])\n"
  expect_core_output(source, ["true", "true", "42"])
}

///|
test "List addAll concatenation repetition and default sort work" {
  let source = "var values = [3, 1]\n" +
    "values.addAll(2..4)\n" +
    "System.print(values.sort())\n" +
    "System.print([1, 2] + (3..4))\n" +
    "System.print([1, 2] * 3)\n" +
    "System.print(\"ab\" * 3)\n"
  expect_core_output(source, [
    "[1, 2, 3, 3, 4]", "[1, 2, 3, 4]", "[1, 2, 1, 2, 1, 2]", "ababab",
  ])
}

///|
test "List custom sort invokes a two argument comparer" {
  let source = "var values = [1, 4, 2, 3]\n" +
    "values.sort(Fn.new { |a, b| a > b })\n" +
    "values\n"
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(value, _) => assert_eq(value.to_text(), "<list>")
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  expect_core_output(source + "System.print(values)\n", ["[4, 3, 2, 1]"])
}

///|
test "List sort matches Wren comparator order and dispatches custom less-than" {
  let source =
    #|class Rank {
    #|  construct new(value) { _value = value }
    #|  value { _value }
    #|  <(other) { _value < other.value }
    #|}
    #|var values = [3, 1, 2]
    #|values.sort { |left, right|
    #|  System.print("%(left) %(right)")
    #|  return left < right
    #|}
    #|System.print(values)
    #|System.print(Fiber.new { [2, 1].sort() }.call())
    #|var ranks = [Rank.new(2), Rank.new(1)]
    #|ranks.sort()
    #|System.print(ranks[0].value)
  expect_core_output(source, ["3 2", "1 2", "[1, 2, 3]", "[1, 2]", "1"])
}

///|
test "Sequence predicates aggregation and joining work on builtins" {
  let source = "var even = Fn.new { |n| n % 2 == 0 }\n" +
    "System.print((1..4).all(even))\n" +
    "System.print((1..4).any(even))\n" +
    "System.print((1..6).count(even))\n" +
    "System.print((1..4).contains(3))\n" +
    "System.print((1..4).join(\"-\"))\n" +
    "System.print((1..4).reduce(Fn.new { |a, b| a + b }))\n" +
    "System.print((1..4).reduce(10, Fn.new { |a, b| a + b }))\n"
  expect_core_output(source, [
    "false", "true", "3", "true", "1-2-3-4", "10", "20",
  ])
}

///|
test "Sequence predicates and emptiness short circuit infinite sources" {
  let source = "var numbers = 0..Num.infinity\n" +
    "System.print(numbers.all(Fn.new { |n| n < 0 }))\n" +
    "System.print(numbers.any(Fn.new { |n| n == 0 }))\n" +
    "System.print(numbers.contains(0))\n" +
    "System.print(numbers.isEmpty)\n"
  expect_core_output(source, ["false", "true", "true", "false"])
}

///|
test "lazy Sequence map observes later source mutations" {
  let source = "var values = [1, 2]\n" +
    "var doubled = values.map(Fn.new { |n| n * 2 })\n" +
    "values.add(3)\n" +
    "System.print(doubled.toList)\n"
  expect_core_output(source, ["[2, 4, 6]"])
}

///|
test "lazy Sequence where skip and take compose" {
  let source = "var selected = (1..10).where(Fn.new { |n| n % 2 == 0 }).skip(1).take(3)\n" +
    "System.print(selected.toList)\n" +
    "System.print(selected.count)\n" +
    "System.print([].isEmpty)\n"
  expect_core_output(source, ["[4, 6, 8]", "3", "true"])
}

///|
test "Sequence each runs callbacks in iteration order" {
  let source = "[1, 2, 3].each(Fn.new { |n| System.print(n) })\n"
  expect_core_output(source, ["1", "2", "3"])
}

///|
test "Map iteration exposes MapEntry key value and text" {
  let source = "var entries = {\"a\": 1, \"b\": 2}.toList\n" +
    "System.print(entries[0].key)\n" +
    "System.print(entries[0].value)\n" +
    "System.print(entries[1])\n"
  expect_core_output(source, ["a", "1", "b:2"])
}

///|
test "System write and aggregate output preserve line boundaries" {
  let source = "System.write(\"a\")\n" +
    "System.writeAll([\"b\", 3])\n" +
    "System.print(\"c\")\n" +
    "System.printAll([1, 2, 3])\n" +
    "System.gc()\n"
  expect_core_output(source, ["ab3c", "123"])
}

///|
test "System.printAll writes each element before evaluating the next" {
  let source =
    #|var values = [1, 2].map { |value|
    #|  System.print("map %(value)")
    #|  return value
    #|}
    #|System.printAll(values)
  expect_core_output(source, ["map 1", "1map 2", "2"])
}

///|
test "System exposes class metadata" {
  let source = "System.print(System.name)\n" +
    "System.print(System.type.name)\n" +
    "System.print(System.supertype.name)\n"
  expect_core_output(source, ["System", "System metaclass", "Object"])
}

///|
test "System clock is a non-negative monotonic duration" {
  expect_core_output(
    "System.print(System.clock >= 0)\nSystem.print(System.clock >= 0)\n",
    ["true", "true"],
  )
}

///|
test "string views expose their Wren core classes" {
  let source = "var text = \"Aé\"\n" +
    "System.print(text.bytes is StringByteSequence)\n" +
    "System.print(text.codePoints is StringCodePointSequence)\n" +
    "System.print(text.bytes is Sequence)\n" +
    "System.print(StringByteSequence.supertype.name)\n"
  expect_core_output(source, ["true", "true", "true", "Sequence"])
}

///|
test "Num.fromString handles extreme exponents without unbounded work" {
  let source = "System.print(Num.fromString(\"0e999999999999999999\"))\n" +
    "System.print(Fiber.new { Num.fromString(\"1e-999999999999999999\") }.try())\n"
  expect_core_output(source, ["0", "Number literal is too large."])
  match @moonwren.run("Num.fromString(\"1e999999999999999999\")\n") {
    @moonwren.ProgramCompleted(_, _) =>
      fail("an overflowing number should fail")
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].code, @moonwren.InvalidNumber)
  }
}

///|
test "Sequence reduce rejects an empty unseeded sequence" {
  match @moonwren.run("[].reduce(Fn.new { |a, b| a + b })\n") {
    @moonwren.ProgramCompleted(_, _) => fail("empty reduce should fail")
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].code, @moonwren.InvalidOperand)
  }
}

///|
test "Sequence take validates non-negative integral counts" {
  match @moonwren.run("[1, 2].take(-1)\n") {
    @moonwren.ProgramCompleted(_, _) => fail("negative take should fail")
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].code, @moonwren.InvalidOperand)
  }
}
