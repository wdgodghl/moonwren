///|
fn expect_value(source : String, expected : @moonwren.Value) -> Unit raise {
  match @moonwren.evaluate(source) {
    @moonwren.EvaluationSucceeded(value) => assert_eq(value, expected)
    @moonwren.EvaluationFailed(issue) => fail(issue.message)
  }
}

///|
test "standalone evaluation executes closure control flow and iterator protocols" {
  let source =
    #|Fn.new {
    #|  var sum = 0
    #|  var n = 0
    #|  while (n < 5) {
    #|    n = n + 1
    #|    if (n == 2) continue
    #|    if (n == 5) break
    #|    sum = sum + n
    #|  }
    #|  for (v in [1, 2, 3]) {
    #|    if (v == 2) continue
    #|    sum = sum + v
    #|  }
    #|  for (v in 3..1) { sum = sum + v }
    #|  for (v in "éA") { sum = sum + v.bytes.count }
    #|  for (key in {"a": 1}.keys) { sum = sum + key.count }
    #|  for (v in (1..3).map { |x| x * 2 }) { sum = sum + v }
    #|  return sum
    #|}.call()
  expect_value(source, @moonwren.Value::number(34))
}

///|
test "standalone evaluation retains class state inheritance and nested closures" {
  let source =
    #|Fn.new {
    #|  class Base {
    #|    construct new(value) { _value = value }
    #|    value { _value }
    #|    value=(value) { _value = value }
    #|    static twice(value) { value * 2 }
    #|  }
    #|  class Child is Base {
    #|    construct new(value) { super(value) }
    #|    value { super.value + 1 }
    #|  }
    #|  var child = Child.new(18)
    #|  child.value = 19
    #|  var make = Fn.new { |value| Fn.new { value + child.value } }
    #|  return Base.twice(make.call(1).call())
    #|}.call()
  expect_value(source, @moonwren.Value::number(42))
}

///|
test "standalone evaluation composes core collection callbacks" {
  let source =
    #|Fn.new {
    #|  var list = [3, 1, 2]
    #|  list.sort { |a, b| a < b }
    #|  var total = list.reduce(0) { |a, b| a + b }
    #|  var mapped = list.map { |v| v * 2 }.where { |v| v > 2 }
    #|  if (!mapped.all { |v| v >= 4 }) return -1
    #|  if (!mapped.any { |v| v == 6 }) return -2
    #|  if (mapped.join(":") != "4:6") return -3
    #|  mapped.each { |v| total = total + v }
    #|  var table = {"total": total}
    #|  table["total"] = table["total"] + mapped.toList.count
    #|  return table["total"]
    #|}.call()
  expect_value(source, @moonwren.Value::number(18))
}

///|
test "standalone evaluation reports errors reached through closure statements" {
  let cases = [
    "Fn.new {\n for (v in 3) {}\n}.call()", "Fn.new {\n while (true) {\n return missing\n }\n}.call()",
    "Fn.new {\n for (v in [1]) {\n return missing\n }\n}.call()", "Fn.new {\n if (true) {\n return missing\n }\n}.call()",
    "Fn.new {\n import \"absent\"\n}.call()", "Fn.new {\n break\n}.call()", "Fn.new {\n continue\n}.call()",
  ]
  for source in cases {
    match @moonwren.evaluate(source) {
      @moonwren.EvaluationFailed(_) => ()
      @moonwren.EvaluationSucceeded(_) =>
        fail("invalid closure must fail: " + source)
    }
  }
}

///|
test "evaluator computes arithmetic precedence" {
  expect_value("1 + 2 * 3 - 4 / 2", @moonwren.Value::number(5.0))
}

///|
test "evaluator concatenates strings" {
  expect_value("\"moon\" + \"wren\"", @moonwren.Value::string("moonwren"))
}

///|
test "evaluator short circuits logical operators" {
  expect_value("false && missing", @moonwren.Value::bool(false))
  expect_value("true || missing", @moonwren.Value::bool(true))
}

///|
test "evaluator selects conditional branch" {
  expect_value("2 > 1 ? \"yes\" : missing", @moonwren.Value::string("yes"))
}

///|
test "evaluator applies numeric bit operations" {
  expect_value("6 & 3", @moonwren.Value::number(2.0))
  expect_value("1 << 4", @moonwren.Value::number(16.0))
}

///|
test "evaluator constructs inclusive and exclusive ranges" {
  expect_value("1..3", @moonwren.Value::range(1.0, 3.0, true))
  expect_value("3...1", @moonwren.Value::range(3.0, 1.0, false))
}

///|
test "range operands must be numbers" {
  match @moonwren.evaluate("1..\"end\"") {
    @moonwren.EvaluationSucceeded(_) => fail("range should fail")
    @moonwren.EvaluationFailed(issue) =>
      assert_eq(issue.code, @moonwren.InvalidOperand)
  }
}

///|
test "range getters expose bounds and endpoint mode" {
  expect_value("(4...2).from", @moonwren.Value::number(4.0))
  expect_value("(4...2).to", @moonwren.Value::number(2.0))
  expect_value("(4...2).min", @moonwren.Value::number(2.0))
  expect_value("(4...2).max", @moonwren.Value::number(4.0))
  expect_value("(4...2).isInclusive", @moonwren.Value::bool(false))
}

///|
test "all values provide a toString getter" {
  expect_value("(1...3).toString", @moonwren.Value::string("1...3"))
  expect_value("true.toString", @moonwren.Value::string("true"))
}

///|
test "evaluator reports invalid operands" {
  match @moonwren.evaluate("\"one\" - 1") {
    @moonwren.EvaluationSucceeded(_) => fail("operation should fail")
    @moonwren.EvaluationFailed(issue) => {
      assert_eq(issue.phase, @moonwren.Runtime)
      assert_eq(issue.code, @moonwren.InvalidOperand)
    }
  }
}

///|
test "functions bind parameters and evaluate their expression body" {
  expect_value(
    "Fn.new { |left, right| left + right }.call(20, 22)",
    @moonwren.Value::number(42.0),
  )
}

///|
test "empty functions return null" {
  expect_value("Fn.new {}.call()", @moonwren.Value::null())
}

///|
test "function calls reject missing arguments" {
  match @moonwren.evaluate("Fn.new { |value| value }.call()") {
    @moonwren.EvaluationSucceeded(_) => fail("call should fail")
    @moonwren.EvaluationFailed(issue) =>
      assert_eq(issue.code, @moonwren.InvalidArity)
  }
}

///|
test "function calls ignore extra arguments like Wren" {
  expect_value(
    "Fn.new { |value| value }.call(42, 99)",
    @moonwren.Value::number(42.0),
  )
}
