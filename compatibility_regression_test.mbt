///|
fn expect_compatibility_regression(
  source : String,
  expected : Array[String],
) -> Unit raise {
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, expected)
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
test "Wren 0.4.0 frozen string-errors output" {
  let source =
    #|var task0 = Fiber.new { "x".contains(42) }
    #|System.print([0, task0.try()])
    #|var task1 = Fiber.new { "x".startsWith(42) }
    #|System.print([1, task1.try()])
    #|var task2 = Fiber.new { "x".endsWith(42) }
    #|System.print([2, task2.try()])
    #|var task3 = Fiber.new { "x".indexOf(42) }
    #|System.print([3, task3.try()])
    #|var task4 = Fiber.new { "x".indexOf("x",true) }
    #|System.print([4, task4.try()])
    #|var task5 = Fiber.new { "x".indexOf("x",1.5) }
    #|System.print([5, task5.try()])
    #|var task6 = Fiber.new { "x".indexOf("x",2) }
    #|System.print([6, task6.try()])
    #|var task7 = Fiber.new { "".indexOf("",0) }
    #|System.print([7, task7.try()])
    #|var task8 = Fiber.new { String.fromCodePoint(true) }
    #|System.print([8, task8.try()])
    #|var task9 = Fiber.new { String.fromCodePoint(1.5) }
    #|System.print([9, task9.try()])
    #|var task10 = Fiber.new { String.fromCodePoint(-1) }
    #|System.print([10, task10.try()])
    #|var task11 = Fiber.new { String.fromCodePoint(1114112) }
    #|System.print([11, task11.try()])
    #|var task12 = Fiber.new { String.fromByte(true) }
    #|System.print([12, task12.try()])
    #|var task13 = Fiber.new { String.fromByte(1.5) }
    #|System.print([13, task13.try()])
    #|var task14 = Fiber.new { String.fromByte(-1) }
    #|System.print([14, task14.try()])
    #|var task15 = Fiber.new { String.fromByte(256) }
    #|System.print([15, task15.try()])
    #|var task16 = Fiber.new { "x"[true] }
    #|System.print([16, task16.try()])
    #|var task17 = Fiber.new { "x"[1.5] }
    #|System.print([17, task17.try()])
    #|var task18 = Fiber.new { "x"[2] }
    #|System.print([18, task18.try()])
    #|var task19 = Fiber.new { "x".bytes[true] }
    #|System.print([19, task19.try()])
    #|var task20 = Fiber.new { "x".codePoints[2] }
    #|System.print([20, task20.try()])
    #|var task21 = Fiber.new { "x".iterate(true) }
    #|System.print([21, task21.try()])
    #|var task22 = Fiber.new { "x".iterate(1.5) }
    #|System.print([22, task22.try()])
    #|var task23 = Fiber.new { "x".iterate(-1) }
    #|System.print([23, task23.try()])
    #|var task24 = Fiber.new { "x".iteratorValue(true) }
    #|System.print([24, task24.try()])
    #|var task25 = Fiber.new { "x".iteratorValue(-1) }
    #|System.print([25, task25.try()])
    #|var task26 = Fiber.new { "x" * true }
    #|System.print([26, task26.try()])
    #|var task27 = Fiber.new { "x" * -1 }
    #|System.print([27, task27.try()])
    #|var task28 = Fiber.new { "x".trim(null) }
    #|System.print([28, task28.try()])
    #|var task29 = Fiber.new { "x".split(null) }
    #|System.print([29, task29.try()])
    #|var task30 = Fiber.new { "x".split("") }
    #|System.print([30, task30.try()])
    #|var task31 = Fiber.new { "x".replace(null,"a") }
    #|System.print([31, task31.try()])
    #|var task32 = Fiber.new { "x".replace("a",null) }
    #|System.print([32, task32.try()])
    #|var task33 = Fiber.new { "x".replace("","a") }
    #|System.print([33, task33.try()])
    #|var task34 = Fiber.new { "x" + 1 }
    #|System.print([34, task34.try()])
    #|var task35 = Fiber.new { MapKeySequence.new(42).type.name }
    #|System.print([35, task35.try()])
    #|var task36 = Fiber.new { StringByteSequence.new(42).type.name }
    #|System.print([36, task36.try()])
    #|var task37 = Fiber.new { SkipSequence.new([],true).type.name }
    #|System.print([37, task37.try()])
    #|var task38 = Fiber.new { TakeSequence.new([],true).type.name }
    #|System.print([38, task38.try()])
  expect_compatibility_regression(source, [
    "[0, Argument must be a string.]", "[1, Argument must be a string.]", "[2, Argument must be a string.]",
    "[3, Argument must be a string.]", "[4, Start must be a number.]", "[5, Start must be an integer.]",
    "[6, Start out of bounds.]", "[7, Start out of bounds.]", "[8, Code point must be a number.]",
    "[9, Code point must be an integer.]", "[10, Code point cannot be negative.]",
    "[11, Code point cannot be greater than 0x10ffff.]", "[12, Byte must be a number.]",
    "[13, Byte must be an integer.]", "[14, Byte cannot be negative.]", "[15, Byte cannot be greater than 0xff.]",
    "[16, Subscript must be a number or a range.]", "[17, Subscript must be an integer.]",
    "[18, Subscript out of bounds.]", "[19, Index must be a number.]", "[20, Index out of bounds.]",
    "[21, Iterator must be a number.]", "[22, Iterator must be an integer.]", "[23, false]",
    "[24, Iterator must be a number.]", "[25, x]", "[26, Count must be a non-negative integer.]",
    "[27, Count must be a non-negative integer.]", "[28, Characters must be a string.]",
    "[29, Delimiter must be a non-empty string.]", "[30, Delimiter must be a non-empty string.]",
    "[31, From must be a non-empty string.]", "[32, To must be a string.]", "[33, From must be a non-empty string.]",
    "[34, Right operand must be a string.]", "[35, MapKeySequence]", "[36, StringByteSequence]",
    "[37, SkipSequence]", "[38, TakeSequence]",
  ])
}

///|
test "Wren 0.4.0 frozen core-sequence-helpers output" {
  let source =
    #|class Callable {
    #|  construct new() {}
    #|  call(value) { value * 2 }
    #|}
    #|class Predicate {
    #|  construct new() {}
    #|  call(value) { value > 1 }
    #|}
    #|class Reducer {
    #|  construct new() {}
    #|  call(left, right) { left + right }
    #|}
    #|var source = [1, 2, 3]
    #|var callable = Callable.new()
    #|System.print(source.map(callable).toList)
    #|System.print(source.where(Predicate.new()).toList)
    #|System.print(source.reduce(0, Reducer.new()))
    #|System.print([].each(42))
    #|System.print([].all(42))
    #|System.print([].any(42))
    #|System.print([].count(42))
    #|System.print([].map(42).count)
    #|System.print([].where(42).count)
    #|System.print(MapSequence.new(source, callable).toList)
    #|System.print(WhereSequence.new(source, Predicate.new()).toList)
    #|System.print(SkipSequence.new(source, 1.5).toList)
    #|System.print(TakeSequence.new(source, 1.5).toList)
    #|System.print(SkipSequence.new(source, -1).toList)
    #|System.print(TakeSequence.new(source, -1).toList)
    #|for (view in [source.map(callable), source.where(Predicate.new()), source.skip(1), source.take(1)]) {
    #|  System.print(view.type.name)
    #|  System.print(view.type.supertype.name)
    #|}
    #|System.print(source.map(callable) is MapSequence)
    #|System.print(source.where(Predicate.new()) is WhereSequence)
    #|System.print(source.skip(1) is SkipSequence)
    #|System.print(source.take(1) is TakeSequence)
    #|System.print(MapKeySequence.new({"one": 1}).toList)
    #|System.print(MapValueSequence.new({"one": 1}).toList)
    #|System.print(StringByteSequence.new("é").toList)
    #|System.print(StringCodePointSequence.new("é").toList)
    #|System.print("é".bytes.toString)
    #|System.print("é".codePoints.toString)
    #|for (task in [Fn.new { "x".trim(42) }, Fn.new { "x".trimStart(42) }, Fn.new { "x".trimEnd(42) }, Fn.new { "x".indexOf(42) }, Fn.new { "x".split("") }, Fn.new { "x".replace("", "x") }]) {
    #|  System.print(Fiber.new(task).try())
    #|}
    #|class SuspendingCallable {
    #|  construct new() {}
    #|  call(value) {
    #|    Fiber.yield(value)
    #|    return value * 2
    #|  }
    #|}
    #|var worker = Fiber.new {
    #|  return source.map(SuspendingCallable.new()).toList
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|var constructed = Fiber.new { MapSequence.new(source, SuspendingCallable.new()).toList }
    #|System.print(constructed.call())
    #|System.print(constructed.call())
    #|System.print(constructed.call())
    #|System.print(constructed.call())
    #|class Limit {
    #|  construct new(value) { _value = value }
    #|  >(other) {
    #|    Fiber.yield(_value)
    #|    return _value > other
    #|  }
    #|  -(other) { Limit.new(_value - other) }
    #|}
    #|var customLimit = Fiber.new { SkipSequence.new(source, Limit.new(2)).toList }
    #|System.print(customLimit.call())
    #|System.print(customLimit.call())
    #|System.print(customLimit.call())
    #|System.print(customLimit.call())
  expect_compatibility_regression(source, [
    "[2, 4, 6]", "[2, 3]", "6", "null", "true", "false", "0", "0", "0", "[2, 4, 6]",
    "[2, 3]", "[3]", "[1]", "[1, 2, 3]", "[]", "MapSequence", "Sequence", "WhereSequence",
    "Sequence", "SkipSequence", "Sequence", "TakeSequence", "Sequence", "true", "true",
    "true", "true", "[one]", "[1]", "[195, 169]", "[233]", "instance of StringByteSequence",
    "instance of StringCodePointSequence", "Characters must be a string.", "Characters must be a string.",
    "Characters must be a string.", "Argument must be a string.", "Delimiter must be a non-empty string.",
    "From must be a non-empty string.", "1", "2", "3", "[2, 4, 6]", "1", "2", "3",
    "[2, 4, 6]", "2", "1", "0", "[3]",
  ])
}

///|
test "Wren 0.4.0 frozen method-body-semantics output" {
  let source =
    #|class Example {
    #|  construct new() {
    #|    _value = 42
    #|  }
    #|  inline { _value }
    #|  multiline {
    #|    _value
    #|  }
    #|  explicit {
    #|    return _value
    #|  }
    #|  static multiline {
    #|    42
    #|  }
    #|  +(other) {
    #|    other
    #|  }
    #|  suspended {
    #|    Fiber.yield("pause")
    #|    _value
    #|  }
    #|}
    #|var example = Example.new()
    #|System.print(example.inline)
    #|System.print(example.multiline)
    #|System.print(example.explicit)
    #|System.print(Example.multiline)
    #|System.print(example + 1)
    #|var worker = Fiber.new { example.suspended }
    #|System.print(worker.call())
    #|System.print(worker.call())
  expect_compatibility_regression(source, [
    "42", "null", "42", "null", "null", "pause", "null",
  ])
}

///|
test "Wren 0.4.0 frozen core-helper-inheritance output" {
  let source =
    #|class Mapping is MapSequence {
    #|  construct new(source, callback) { super(source, callback) }
    #|  iteratorValue(cursor) { super.iteratorValue(cursor) + 1 }
    #|}
    #|var mapping = Mapping.new([1,2], Fn.new { |value| value * 2 })
    #|System.print(mapping.toList)
    #|System.print(mapping is MapSequence)
    #|System.print(mapping is Sequence)
    #|System.print(Mapping.supertype == MapSequence)
    #|class Filtering is WhereSequence {
    #|  construct new(source, callback) { super(source, callback) }
    #|}
    #|System.print(Filtering.new([1,2,3], Fn.new { |value| value > 1 }).toList)
    #|class Skipping is SkipSequence {
    #|  construct new(source, count) { super(source, count) }
    #|}
    #|System.print(Skipping.new([1,2,3], 1).toList)
    #|class Taking is TakeSequence {
    #|  construct new(source, count) { super(source, count) }
    #|}
    #|System.print(Taking.new([1,2,3], 2).toList)
    #|class ByteView is StringByteSequence {
    #|  construct new(source) { super(source) }
    #|  count { super.count + 1 }
    #|}
    #|var bytes = ByteView.new("é")
    #|System.print(bytes.toList)
    #|System.print(bytes[1])
    #|System.print(bytes.count)
    #|System.print(bytes is StringByteSequence)
    #|class PointView is StringCodePointSequence {
    #|  construct new(source) { super(source) }
    #|}
    #|System.print(PointView.new("é").toList)
    #|class Keys is MapKeySequence {
    #|  construct new(source) { super(source) }
    #|}
    #|class Values is MapValueSequence {
    #|  construct new(source) { super(source) }
    #|}
    #|var map = {"a": 40}
    #|var keys = Keys.new(map)
    #|var values = Values.new(map)
    #|map["b"] = 2
    #|System.print(keys.count)
    #|System.print(keys.contains("b"))
    #|System.print(values.reduce(0) { |left, right| left + right })
    #|class Entry is MapEntry {
    #|  construct new(key, value) { super(key, value) }
    #|}
    #|var entry = Entry.new("x", 42)
    #|System.print(entry.key)
    #|System.print(entry.value)
    #|System.print(entry)
    #|System.print(entry is MapEntry)
    #|class Plain is Object { construct new() {} }
    #|System.print(Plain.new() is Object)
    #|class SuspendingMap is MapSequence {
    #|  construct new(source, callback) { super(source, callback) }
    #|  iteratorValue(cursor) {
    #|    var value = super.iteratorValue(cursor)
    #|    Fiber.yield(value)
    #|    return value + 1
    #|  }
    #|}
    #|var worker = Fiber.new {
    #|  return SuspendingMap.new([1,2], Fn.new { |value| value * 2 }).toList
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|System.print(worker.call())
  expect_compatibility_regression(source, [
    "[3, 5]", "true", "true", "true", "[2, 3]", "[2, 3]", "[1, 2]", "[195, 169]",
    "169", "3", "true", "[233]", "2", "true", "42", "x", "42", "x:42", "true", "true",
    "2", "4", "[3, 5]",
  ])
}

///|
test "Wren 0.4.0 frozen class-metaclass-identity output" {
  let source =
    #|class A { construct new() {} }
    #|class B is A { construct new() { super() } }
    #|System.print(B is A)
    #|System.print(A is A.type)
    #|System.print(A.new() is A.type)
    #|System.print(A.new() is A)
    #|System.print(B.new() is A)
    #|System.print(A.type.supertype.name)
    #|System.print(A.type.type.name)
    #|System.print(A.type is Class)
    #|System.print(System.type.name)
    #|System.print(System is System.type)
    #|System.print(Num is Num.type)
    #|var make = Fn.new {
    #|  class Repeated {}
    #|  return Repeated
    #|}
    #|var First = make.call()
    #|var Second = make.call()
    #|System.print(First == Second)
    #|System.print(First.type == Second.type)
    #|System.print(First.type.name)
    #|var names = {}
    #|names[First.type] = 40
    #|names[Second.type] = 2
    #|System.print(names.count)
    #|System.print(names[First.type] + names[Second.type])
  expect_compatibility_regression(source, [
    "false", "true", "false", "true", "true", "Class", "Class", "true", "System metaclass",
    "true", "true", "false", "false", "Repeated metaclass", "2", "42",
  ])
}

///|
test "Wren 0.4.0 frozen super-core-dispatch output" {
  let source =
    #|class Parent {
    #|  construct new() {}
    #|}
    #|class Child is Parent {
    #|  construct new() { super() }
    #|  text { super.toString }
    #|  kind { super.type }
    #|}
    #|var child = Child.new()
    #|System.print(Fiber.new { child.text }.try())
    #|System.print(Fiber.new { child.kind.name }.try())
    #|class Numbers is Sequence {
    #|  construct new() {}
    #|  iterate(cursor) { cursor ? null : 1 }
    #|  iteratorValue(cursor) { 42 }
    #|  isEmpty { super.isEmpty }
    #|  mapped { super.map(Fn.new { |n| n * 2 }).toList }
    #|}
    #|System.print(Fiber.new { Numbers.new().isEmpty }.try())
    #|System.print(Fiber.new { Numbers.new().mapped }.try())
    #|class Root {
    #|  construct new() {}
    #|  kind { super.type }
    #|  static label { super.name }
    #|}
    #|System.print(Fiber.new { Root.new().kind.name }.try())
    #|System.print(Fiber.new { Root.label }.try())
    #|class Suspending is Sequence {
    #|  construct new() {}
    #|  iterate(cursor) {
    #|    Fiber.yield("iterate")
    #|    return cursor ? null : 1
    #|  }
    #|  iteratorValue(cursor) {
    #|    Fiber.yield("value")
    #|    return 42
    #|  }
    #|  count { super.count }
    #|  isEmpty { super.isEmpty }
    #|  toList { super.toList }
    #|  each(callback) { super.each(callback) }
    #|}
    #|var worker = Fiber.new {
    #|  var sequence = Suspending.new()
    #|  System.print(sequence.count)
    #|  System.print(sequence.isEmpty)
    #|  System.print(sequence.toList)
    #|  sequence.each { |n| Fiber.yield(n) }
    #|  return "done"
    #|}
    #|while (!worker.isDone) System.print(worker.call())
  expect_compatibility_regression(source, [
    "instance of Child", "Child", "false", "[84]", "Root", "Root", "iterate", "value",
    "iterate", "1", "iterate", "false", "iterate", "value", "iterate", "[42]", "iterate",
    "value", "42", "iterate", "done",
  ])
}

///|
test "Wren 0.4.0 frozen core-internal-methods output" {
  let source =
    #|var attributes = ClassAttributes.new(42, "methods")
    #|System.print(attributes.type == ClassAttributes)
    #|System.print(attributes is ClassAttributes)
    #|System.print(attributes.self)
    #|System.print(attributes.methods)
    #|System.print(attributes)
    #|class Details is ClassAttributes {
    #|  construct new(a, b) { super(a, b) }
    #|}
    #|System.print(Details.new("a", "b"))
    #|#!tag
    #|class Tagged {}
    #|System.print(Tagged.attributes.type == ClassAttributes)
    #|System.print(Tagged.attributes is ClassAttributes)
    #|System.print(Tagged.attributes.self[null]["tag"])
    #|class Console is System {
    #|  construct new() {}
    #|  static parent { super.supertype }
    #|}
    #|System.print(Console.supertype == System)
    #|System.print(Console.new() is System)
    #|System.print(Console.parent == System)
    #|var list = []
    #|System.print(list.addCore_(42) == list)
    #|System.print(list)
    #|var map = {}
    #|System.print(map.addCore_("answer", 42) == map)
    #|System.print(map["answer"])
    #|System.writeString_("direct")
    #|System.print(System.writeObject_(42))
    #|System.print(" xxx ".trim_(" x", false, false).bytes.toList)
    #|System.print(" xxx ".trim_(" x", true, false).bytes.toList)
    #|System.print(" xxx ".trim_(" x", false, true).bytes.toList)
    #|var values = [5, 2, 4, 1, 3]
    #|System.print(values.partition_(0, 4, Fn.new { |a, b| a < b }))
    #|System.print(values)
    #|System.print(values.quicksort_(0, 4, Fn.new { |a, b| a < b }))
    #|System.print(values)
    #|class Compare {
    #|  construct new() {}
    #|  call(a, b) { a > b }
    #|}
    #|values.quicksort_(0, 4, Compare.new())
    #|System.print(values)
    #|var worker = Fiber.new {
    #|  values.quicksort_(0, 4, Fn.new { |a, b|
    #|    Fiber.yield("compare")
    #|    return a < b
    #|  })
    #|  return values
    #|}
    #|while (!worker.isDone) System.print(worker.call())
  expect_compatibility_regression(source, [
    "true", "true", "42", "methods", "attributes:42 methods:methods", "attributes:a methods:b",
    "true", "true", "[null]", "true", "true", "true", "true", "[42]", "true", "42",
    "direct42null", "[32, 120, 120, 120, 32]", "[]", "[]", "2", "[2, 1, 3, 5, 4]",
    "null", "[1, 2, 3, 4, 5]", "[5, 4, 3, 2, 1]", "compare", "compare", "compare",
    "compare", "compare", "compare", "compare", "compare", "compare", "compare",
    "[1, 2, 3, 4, 5]",
  ])
}

///|
test "Wren 0.4.0 frozen class-layout-validation output" {
  let source =
    #|foreign class Resource {}
    #|System.print(Resource.name)
    #|System.print(Fiber.new {
    #|  class Child is Resource {}
    #|}.try())
    #|System.print(Fiber.new {
    #|  foreign class Child is MapEntry {}
    #|}.try())
    #|class Fields {
    #|  stored { _stored }
    #|}
    #|System.print(Fiber.new {
    #|  foreign class Child is Fields {}
    #|}.try())
    #|foreign class Stateless is Object {}
    #|System.print(Stateless.supertype == Object)
    #|class Parent {
    #|  static value { 42 }
    #|  static method() { 42 }
    #|}
    #|class Child is Parent {
    #|  static value { super.value }
    #|  static method() { super.method() }
    #|  static kind { super.type }
    #|}
    #|System.print(Fiber.new { Child.value }.try())
    #|System.print(Fiber.new { Child.method() }.try())
    #|System.print(Child.kind == Child.type)
  expect_compatibility_regression(source, [
    "Resource", "Class 'Child' cannot inherit from foreign class 'Resource'.", "Foreign class 'Child' may not inherit from a class with fields.",
    "Foreign class 'Child' may not inherit from a class with fields.", "true", "Class does not implement 'value'.",
    "Class does not implement 'method()'.", "true",
  ])
}

///|
test "Wren 0.4.0 frozen number-text-parsing output" {
  let source =
    #|for (text in ["", " ", "\t\r\n\v\f", "-0", "+0", "0x10", "-0X1.8P+2",
    #|              "0x.8", "0x1.", "0x", ".5", "1.", " 1 ", "\u00a01", "1\u00a0",
    #|              "1\0", "0e99999", "1e99999", "1e-99999", "1e999x", "1e-999x",
    #|              "0x0p99999", "0x1p-1074", "0x1p-1075", "inf", "+INFINITY", "-inf",
    #|              "infinit", "infinite", "1e+", "0x1p+"]) {
    #|  System.print(Fiber.new { Num.fromString(text) }.try())
    #|}
    #|System.print(1 / Num.fromString("-0"))
    #|System.print(Fiber.new { Num.fromString(42) }.try())
    #|System.print(0x)
    #|System.print(0x7fffffffffffffff)
  expect_compatibility_regression(source, [
    "null", "0", "0", "-0", "0", "16", "-6", "0.5", "1", "null", "0.5", "1", "1",
    "null", "null", "null", "0", "Number literal is too large.", "Number literal is too large.",
    "Number literal is too large.", "Number literal is too large.", "0", "4.9406564584125e-324",
    "Number literal is too large.", "infinity", "infinity", "-infinity", "null",
    "null", "null", "null", "-infinity", "Argument must be a string.", "0", "9.2233720368548e+18",
  ])
}

///|
test "Wren 0.4.0 frozen number-format output" {
  let source =
    #|for (number in [0, -0, 0.00001, 0.0000001, 0.0001, 1.25, -12.5,
    #|                123456789012345, 123456789012355, -123456789012345,
    #|                999999999999995, 1e23, 1e-30, 1.7976931348623157e308,
    #|                2.2250738585072014e-308, Num.fromString("0x1p-1074"),
    #|                Num.fromString("0x1p-1073"), Num.fromString("0x1.0000000000001p-1022"),
    #|                Num.infinity, -Num.infinity, 0 / 0]) {
    #|  System.print(number)
    #|}
  expect_compatibility_regression(source, [
    "0", "-0", "1e-05", "1e-07", "0.0001", "1.25", "-12.5", "1.2345678901234e+14",
    "1.2345678901236e+14", "-1.2345678901234e+14", "1e+15", "1e+23", "1e-30", "1.7976931348623e+308",
    "2.2250738585072e-308", "4.9406564584125e-324", "9.8813129168249e-324", "2.2250738585072e-308",
    "infinity", "-infinity", "nan",
  ])
}

///|
test "Wren 0.4.0 frozen core-errors output" {
  let source =
    #|System.print(Fiber.new { []["x"] }.try())
    #|System.print(Fiber.new { [][0.5] }.try())
    #|System.print(Fiber.new { [][0] }.try())
    #|System.print(Fiber.new { [1][Num.infinity] }.try())
    #|System.print(Fiber.new { [1][0]=2 }.try())
    #|System.print(Fiber.new { [1]["x"]=2 }.try())
    #|System.print(Fiber.new { [1][0.5]=2 }.try())
    #|System.print(Fiber.new { [1].insert("x",2) }.try())
    #|System.print(Fiber.new { [1].insert(0.5,2) }.try())
    #|System.print(Fiber.new { [1].insert(8,2) }.try())
    #|System.print(Fiber.new { [1].removeAt("x") }.try())
    #|System.print(Fiber.new { [1].removeAt(0.5) }.try())
    #|System.print(Fiber.new { [1].removeAt(8) }.try())
    #|System.print(Fiber.new { [1].swap("x",0) }.try())
    #|System.print(Fiber.new { [1].swap(0,"x") }.try())
    #|System.print(Fiber.new { [1].swap(0,0.5) }.try())
    #|System.print(Fiber.new { [1].swap(0,4) }.try())
    #|System.print(Fiber.new { List.filled("x",0) }.try())
    #|System.print(Fiber.new { List.filled(0.5,0) }.try())
    #|System.print(Fiber.new { List.filled(-1,0) }.try())
    #|System.print(Fiber.new { [1].iterate("x") }.try())
    #|System.print(Fiber.new { [1].iterate(0.5) }.try())
    #|System.print(Fiber.new { [1].iteratorValue("x") }.try())
    #|System.print(Fiber.new { [1].iteratorValue(0.5) }.try())
    #|System.print(Fiber.new { [1].iteratorValue(8) }.try())
    #|System.print(Fiber.new { [1][0.5..0] }.try())
    #|System.print(Fiber.new { [1][0..0.5] }.try())
    #|System.print(Fiber.new { [1][8..0] }.try())
    #|System.print(Fiber.new { [1][0..8] }.try())
    #|System.print(Fiber.new { "a"[0.5..0] }.try())
    #|System.print(Fiber.new { "a"[0..0.5] }.try())
    #|System.print(Fiber.new { "a"[8..0] }.try())
    #|System.print(Fiber.new { "a"[0..8] }.try())
    #|System.print(Fiber.new { {}[[]] }.try())
    #|System.print(Fiber.new { {}.containsKey([]) }.try())
    #|System.print(Fiber.new { {}.remove([]) }.try())
    #|System.print(Fiber.new { {}.addCore_([],42) }.try())
    #|System.print(Fiber.new { {}.iterate("x") }.try())
    #|System.print(Fiber.new { {}.iterate(0.5) }.try())
    #|System.print(Fiber.new { {}.iteratorValue("x") }.try())
    #|System.print(Fiber.new { {}.iteratorValue(0.5) }.try())
    #|System.print(Fiber.new { {}.iteratorValue(0) }.try())
    #|System.print(Fiber.new { {}.keyIteratorValue_("x") }.try())
    #|System.print(Fiber.new { {}.valueIteratorValue_(0) }.try())
    #|System.print(Fiber.new { (0..1).iterate("x") }.try())
    #|System.print(Fiber.new { (0..1).iteratorValue("x") }.try())
    #|System.print(Fiber.new { 2.pow("x") }.try())
    #|System.print(Fiber.new { 2.atan("x") }.try())
    #|System.print(Fiber.new { 2.min("x") }.try())
    #|System.print(Fiber.new { 2.max("x") }.try())
    #|System.print(Fiber.new { 2.clamp("x",2) }.try())
    #|System.print(Fiber.new { 2.clamp(0,"x") }.try())
    #|System.print(Fiber.new { Fn.new(42) }.try())
    #|System.print(Fiber.new { Fiber.new(42) }.try())
    #|System.print(Fiber.new { Fn.new { |x| x }.call() }.try())
    #|System.print(Fiber.new { [1].skip("x") }.try())
    #|System.print(Fiber.new { [1].skip(0.5) }.try())
    #|System.print(Fiber.new { [1].skip(-1) }.try())
    #|System.print(Fiber.new { [1].take("x") }.try())
    #|System.print(Fiber.new { [1].take(0.5) }.try())
    #|System.print(Fiber.new { [1].take(-1) }.try())
    #|System.print(Fiber.new { [].reduce(Fn.new { |a,b| a+b }) }.try())
    #|System.print(Fiber.new { [1].join(42) }.try())
    #|System.print(Fiber.new { [1].sort(42) }.try())
    #|System.print(Fiber.new { String.fromByte("x") }.try())
    #|System.print(Fiber.new { String.fromByte(0.5) }.try())
    #|System.print(Fiber.new { String.fromByte(-1) }.try())
    #|System.print(Fiber.new { String.fromByte(256) }.try())
    #|System.print(Fiber.new { [].join(42) }.try())
    #|System.print(Fiber.new { [1,2].join(42) }.try())
    #|System.print(Fiber.new { [1].iteratorValue(-1) }.try())
    #|System.print(Fiber.new { 2.clamp(10,0) }.try())
    #|System.print(Fiber.new { (0/0).min(1) }.try())
    #|System.print(Fiber.new { (0/0).max(1) }.try())
    #|System.print(Fiber.new { (1/(-0.0).min(0.0)) }.try())
    #|System.print(Fiber.new { [String.fromByte(255), "é"].join(String.fromByte(254)).bytes.toList }.try())
    #|System.print(Fiber.new { {}.join(42) }.try())
    #|System.print(Fiber.new { "".join(42) }.try())
    #|System.print(Fiber.new { "a".join(42) }.try())
    #|System.print(Fiber.new { [].add() }.try())
    #|System.print(Fiber.new { [].add(1,2) }.try())
    #|System.print(Fiber.new { List.new(1) }.try())
    #|System.print(Fiber.new { List.filled(1) }.try())
    #|System.print(Fiber.new { Map.new(1) }.try())
    #|System.print(Fiber.new { Num.fromString() }.try())
    #|System.print(Fiber.new { Num.fromString("1","2") }.try())
    #|System.print(Fiber.new { String.fromByte() }.try())
    #|System.print(Fiber.new { String.fromCodePoint() }.try())
    #|System.print(Fiber.new { Fiber.new() }.try())
    #|System.print(Fiber.new { Fn.new() }.try())
    #|System.print(Fiber.new { System.print(1,2) }.try())
    #|System.print(Fiber.new { System.write() }.try())
    #|System.print(Fiber.new { System.writeObject_() }.try())
    #|System.print(Fiber.new { [].join(1,2) }.try())
    #|System.print(Fiber.new { [].reduce() }.try())
    #|System.print(Fiber.new { [].sort(1,2) }.try())
    #|System.print(Fiber.new { [].clear(1) }.try())
    #|System.print(Fiber.new { (0..1).iterate() }.try())
    #|System.print(Fiber.new { Fiber.new(Fn.new { |a,b| a }) }.try())
    #|System.print(Fiber.new { 42.missing() }.try())
    #|System.print(Fiber.new { 42.missing }.try())
    #|System.print(Fiber.new { [].missing() }.try())
    #|System.print(Fiber.new { [].missing }.try())
    #|System.print(Fiber.new { "x".missing() }.try())
    #|System.print(Fiber.new { "x".missing }.try())
    #|System.print(Fiber.new { {}.missing() }.try())
    #|System.print(Fiber.new { {}.missing }.try())
    #|System.print(Fiber.new { Num.missing() }.try())
    #|System.print(Fiber.new { Num.missing }.try())
    #|System.print(Fiber.new { Num.type.missing() }.try())
    #|System.print(Fiber.new { Num.type.missing }.try())
    #|System.print(Fiber.new { Class.missing() }.try())
    #|System.print(Fiber.new { Class.missing }.try())
    #|System.print(Fiber.new { System.missing() }.try())
    #|System.print(Fiber.new { System.missing }.try())
    #|System.print(Fiber.new { Fn.new {}.missing() }.try())
    #|System.print(Fiber.new { Fn.new {}.missing }.try())
    #|System.print(Fiber.new { Fiber.new {}.missing() }.try())
    #|System.print(Fiber.new { Fiber.new {}.missing }.try())
    #|System.print(Fiber.new { MapSequence.new([], null).missing() }.try())
    #|System.print(Fiber.new { MapSequence.new([], null).missing }.try())
    #|System.print(Fiber.new { ClassAttributes.new(null,null).missing() }.try())
    #|System.print(Fiber.new { ClassAttributes.new(null,null).missing }.try())
  expect_compatibility_regression(source, [
    "Subscript must be a number or a range.", "Subscript must be an integer.", "Subscript out of bounds.",
    "Subscript out of bounds.", "2", "Subscript must be a number.", "Subscript must be an integer.",
    "Index must be a number.", "Index must be an integer.", "Index out of bounds.",
    "Index must be a number.", "Index must be an integer.", "Index out of bounds.",
    "Index 0 must be a number.", "Index 1 must be a number.", "Index 1 must be an integer.",
    "Index 1 out of bounds.", "Size must be a number.", "Size must be an integer.",
    "Size cannot be negative.", "Iterator must be a number.", "Iterator must be an integer.",
    "Iterator must be a number.", "Iterator must be an integer.", "Iterator out of bounds.",
    "Range start must be an integer.", "Range end must be an integer.", "Range start out of bounds.",
    "Range end out of bounds.", "Range start must be an integer.", "Range end must be an integer.",
    "Range start out of bounds.", "Range end out of bounds.", "Key must be a value type.",
    "Key must be a value type.", "Key must be a value type.", "Key must be a value type.",
    "false", "false", "Iterator must be a number.", "Iterator must be an integer.",
    "Iterator out of bounds.", "Iterator must be a number.", "Iterator out of bounds.",
    "Iterator must be a number.", "x", "Power value must be a number.", "x value must be a number.",
    "Other value must be a number.", "Other value must be a number.", "Min value must be a number.",
    "Max value must be a number.", "Argument must be a function.", "Argument must be a function.",
    "Function expects more arguments.", "Count must be a non-negative integer.",
    "Count must be a non-negative integer.", "Count must be a non-negative integer.",
    "Count must be a non-negative integer.", "Count must be a non-negative integer.",
    "Count must be a non-negative integer.", "Can't reduce an empty sequence.", "1",
    "Comparer must be a function.", "Byte must be a number.", "Byte must be an integer.",
    "Byte cannot be negative.", "Byte cannot be greater than 0xff.", "", "Right operand must be a string.",
    "1", "10", "1", "1", "-infinity", "[255, 254, 195, 169]", "", "", "a", "List does not implement 'add()'.",
    "List does not implement 'add(_,_)'.", "List metaclass does not implement 'new(_)'.",
    "List metaclass does not implement 'filled(_)'.", "Map metaclass does not implement 'new(_)'.",
    "Num metaclass does not implement 'fromString()'.", "Num metaclass does not implement 'fromString(_,_)'.",
    "String metaclass does not implement 'fromByte()'.", "String metaclass does not implement 'fromCodePoint()'.",
    "Fiber metaclass does not implement 'new()'.", "Fn metaclass does not implement 'new()'.",
    "System metaclass does not implement 'print(_,_)'.", "System metaclass does not implement 'write()'.",
    "System metaclass does not implement 'writeObject_()'.", "List does not implement 'join(_,_)'.",
    "List does not implement 'reduce()'.", "List does not implement 'sort(_,_)'.",
    "List does not implement 'clear(_)'.", "Range does not implement 'iterate()'.",
    "Function cannot take more than one parameter.", "Num does not implement 'missing()'.",
    "Num does not implement 'missing'.", "List does not implement 'missing()'.",
    "List does not implement 'missing'.", "String does not implement 'missing()'.",
    "String does not implement 'missing'.", "Map does not implement 'missing()'.",
    "Map does not implement 'missing'.", "Num metaclass does not implement 'missing()'.",
    "Num metaclass does not implement 'missing'.", "Class does not implement 'missing()'.",
    "Class does not implement 'missing'.", "Class does not implement 'missing()'.",
    "Class does not implement 'missing'.", "System metaclass does not implement 'missing()'.",
    "System metaclass does not implement 'missing'.", "Fn does not implement 'missing()'.",
    "Fn does not implement 'missing'.", "Fiber does not implement 'missing()'.",
    "Fiber does not implement 'missing'.", "MapSequence does not implement 'missing()'.",
    "MapSequence does not implement 'missing'.", "ClassAttributes does not implement 'missing()'.",
    "ClassAttributes does not implement 'missing'.",
  ])
}

///|
test "Wren 0.4.0 frozen sequence-join-semantics output" {
  let source =
    #|System.print([].join(42))
    #|System.print([1].join(42))
    #|System.print(Fiber.new { [1, 2].join(42) }.try())
    #|var raw = String.fromByte(255)
    #|var separator = String.fromByte(254)
    #|System.print([raw, "é"].join(separator).bytes.toList)
    #|System.print([raw].toString.bytes.toList)
    #|System.print(MapEntry.new(raw, separator).toString.bytes.toList)
    #|System.print({raw: separator}.toString.bytes.toList)
    #|class Item {
    #|  construct new(number) { _number = number }
    #|  toString {
    #|    Fiber.yield(_number)
    #|    return String.fromByte(255)
    #|  }
    #|}
    #|var worker = Fiber.new { [Item.new(1), Item.new(2)].join(separator).bytes.toList }
    #|while (!worker.isDone) System.print(worker.call())
    #|var events = []
    #|class Inspect {
    #|  construct new() {}
    #|  toString {
    #|    events.add("formatted")
    #|    return "value"
    #|  }
    #|}
    #|System.print(Fiber.new { [1, Inspect.new()].join(42) }.try())
    #|System.print(events)
    #|class Invalid {
    #|  construct new() {}
    #|  toString { 42 }
    #|}
    #|System.print(Fiber.new { [Invalid.new()].join() }.try())
    #|var mapped = {"key": Item.new(3)}
    #|worker = Fiber.new { mapped.join() }
    #|while (!worker.isDone) System.print(worker.call())
  expect_compatibility_regression(source, [
    "", "1", "Right operand must be a string.", "[255, 254, 195, 169]", "[91, 255, 93]",
    "[255, 58, 254]", "[123, 255, 58, 32, 254, 125]", "1", "2", "[255, 254, 255]",
    "Right operand must be a string.", "[]", "Right operand must be a string.", "3",
    "key:�",
  ])
}

///|
test "Wren 0.4.0 frozen sequence-any-results output" {
  let source =
    #|System.print([null].any { |x| x })
    #|System.print([false, null].any { |x| x })
    #|System.print([null, false].any { |x| x })
    #|System.print([].any { |x| x })
    #|System.print([].any(42))
    #|System.print([false, 0, null].any { |x| x })
    #|System.print([null, "", false].any { |x| x } == "")
    #|System.print([null].any { |x| x } == null)
    #|var calls = []
    #|var token = {}
    #|var result = [false, token, "unreached"].any { |x|
    #|  calls.add(x)
    #|  return x
    #|}
    #|System.print(Object.same(result, token))
    #|System.print(calls.count)
    #|System.print([].all { |x| x })
    #|System.print([null].all { |x| x })
    #|System.print([1, "last"].all { |x| x })
    #|
    #|calls = []
    #|var worker = Fiber.new {
    #|  return [null, false, null].any { |x|
    #|    calls.add(x)
    #|    return Fiber.yield(x)
    #|  }
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call(false))
    #|System.print(worker.call(null))
    #|System.print(worker.call(null))
    #|System.print(worker.isDone)
    #|System.print(calls)
    #|
    #|calls = []
    #|worker = Fiber.new {
    #|  return [null, false, "unreached"].any { |x|
    #|    calls.add(x)
    #|    return Fiber.yield(x)
    #|  }
    #|}
    #|System.print(worker.call())
    #|result = worker.call(token)
    #|System.print(Object.same(result, token))
    #|System.print(calls.count)
    #|System.print(worker.isDone)
    #|
    #|worker = Fiber.new {
    #|  return [false, null].map { |x|
    #|    Fiber.yield("map")
    #|    return x
    #|  }.any { |x| x }
    #|}
    #|while (!worker.isDone) System.print(worker.call())
    #|
    #|class Values is Sequence {
    #|  construct new() {}
    #|  iterate(cursor) {
    #|    Fiber.yield("iterate")
    #|    return cursor == null ? 0 : (cursor == 0 ? 1 : false)
    #|  }
    #|  iteratorValue(cursor) {
    #|    Fiber.yield("value")
    #|    return cursor == 0 ? false : null
    #|  }
    #|}
    #|worker = Fiber.new { Values.new().any { |x| x } }
    #|while (!worker.isDone) System.print(worker.call())
    #|
    #|worker = Fiber.new {
    #|  return [false, null].any { |x|
    #|    Fiber.yield("first")
    #|    return Fiber.yield("second")
    #|  }
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|System.print(worker.call(false))
    #|System.print(worker.call())
    #|System.print(worker.call(null))
    #|System.print(worker.isDone)
  expect_compatibility_regression(source, [
    "null", "null", "false", "false", "false", "0", "true", "true", "true", "2",
    "true", "null", "last", "null", "false", "null", "null", "true", "[null, false, null]",
    "null", "true", "1", "true", "map", "map", "null", "iterate", "value", "iterate",
    "value", "iterate", "null", "first", "second", "first", "second", "null", "true",
  ])
}

///|
test "Wren 0.4.0 frozen lazy-source-read-effects output" {
  let source =
    #|class Probe is Sequence {
    #|  construct new(events, changing, yielding, failOnRepeat) {
    #|    _events = events
    #|    _changing = changing
    #|    _yielding = yielding
    #|    _failOnRepeat = failOnRepeat
    #|    _reads = 0
    #|    _previous = null
    #|  }
    #|  reads { _reads }
    #|  iterate(cursor) { cursor == null ? 0 : (cursor < 2 ? cursor + 1 : false) }
    #|  iteratorValue(cursor) {
    #|    _reads = _reads + 1
    #|    var read = _reads
    #|    _events.add("read %(cursor):%(read)")
    #|    if (_yielding) {
    #|      Fiber.yield("source %(cursor):%(read)")
    #|      Fiber.yield("resume source %(cursor):%(read)")
    #|    }
    #|    if (_failOnRepeat && _previous == cursor) Fiber.abort("repeat %(cursor)")
    #|    _previous = cursor
    #|    return _changing ? cursor + read : cursor + 1
    #|  }
    #|}
    #|
    #|var run = Fn.new { |label, pipeline, changing, yielding, mapYielding, failOnRepeat|
    #|  System.print(label)
    #|  var events = []
    #|  var source = Probe.new(events, changing, yielding, failOnRepeat)
    #|  var worker = Fiber.new {
    #|    var mapped = source.map { |value|
    #|      events.add("map %(value)")
    #|      if (mapYielding) {
    #|        Fiber.yield("map %(value)")
    #|        Fiber.yield("resume map %(value)")
    #|      }
    #|      return value
    #|    }
    #|    return pipeline.call(mapped).toList
    #|  }
    #|  while (!worker.isDone) System.print(worker.try())
    #|  System.print(source.reads)
    #|  System.print(events)
    #|}
    #|var filter = Fn.new { |values| values.where { |x| x > 1 } }
    #|run.call("plain", filter, false, false, false, false)
    #|run.call("source yields", filter, false, true, false, false)
    #|run.call("source and mapper yield", filter, false, true, true, false)
    #|run.call("changing values", filter, true, false, false, false)
    #|run.call("changing values with suspension", filter, true, true, true, false)
    #|run.call("two maps", Fn.new { |values|
    #|  values.map { |x| x }.where { |x| x > 1 }
    #|}, false, true, true, false)
    #|run.call("two filters", Fn.new { |values|
    #|  values.where { |x| x > 0 }.where { |x| x > 1 }
    #|}, false, true, true, false)
    #|run.call("filter then skip and take", Fn.new { |values|
    #|  values.where { |x| x > 1 }.skip(0).take(2)
    #|}, false, true, true, false)
    #|run.call("skip then filter and take", Fn.new { |values|
    #|  values.skip(1).where { |x| x > 1 }.take(2)
    #|}, false, true, true, false)
    #|run.call("rejected values", Fn.new { |values|
    #|  values.where { |x| false }
    #|}, false, true, true, false)
    #|run.call("second read fails", filter, false, true, true, true)
    #|
    #|var events = []
    #|var source = Probe.new(events, true, true, false)
    #|var worker = Fiber.new {
    #|  var selected = source.map { |x| x }.where { |x| x > 1 }
    #|  var cursor = selected.iterate(null)
    #|  var first = selected.iteratorValue(cursor)
    #|  var second = selected.iteratorValue(cursor)
    #|  return [first, second]
    #|}
    #|System.print("repeated explicit values")
    #|while (!worker.isDone) System.print(worker.call())
    #|System.print(source.reads)
    #|System.print(events)
    #|
    #|source = Probe.new([], false, false, false)
    #|var positioned = source.map { |x| Fiber.abort("position must not map") }
    #|System.print("position checks")
    #|System.print(positioned.skip(1).take(1).isEmpty)
    #|System.print(positioned.skip(3).isEmpty)
    #|System.print(positioned.take(0).isEmpty)
    #|System.print(source.reads)
    #|
    #|source = Probe.new([], false, false, false)
    #|var all = source.map { |x| x }.where { |x| x > 1 }
    #|System.print("other consumers")
    #|System.print(all.count)
    #|System.print(source.reads)
    #|System.print(all.join(","))
    #|System.print(source.reads)
    #|System.print(all.reduce(0) { |a, b| a + b })
    #|System.print(source.reads)
    #|
    #|class Resumed is Sequence {
    #|  construct new() { _reads = 0 }
    #|  reads { _reads }
    #|  iterate(cursor) { cursor == null ? 0 : (cursor < 2 ? cursor + 1 : false) }
    #|  iteratorValue(cursor) {
    #|    _reads = _reads + 1
    #|    var input = Fiber.yield("input %(cursor)")
    #|    return cursor + input
    #|  }
    #|}
    #|var resumed = Resumed.new()
    #|worker = Fiber.new { resumed.map { |x| x }.where { |x| x > 1 }.toList }
    #|System.print("resume values")
    #|while (!worker.isDone) System.print(worker.call(10))
    #|System.print(resumed.reads)
  expect_compatibility_regression(source, [
    "plain", "[2, 3]", "5", "[read 0:1, map 1, read 1:2, map 2, read 1:3, map 2, read 2:4, map 3, read 2:5, map 3]",
    "source yields", "source 0:1", "resume source 0:1", "source 1:2", "resume source 1:2",
    "source 1:3", "resume source 1:3", "source 2:4", "resume source 2:4", "source 2:5",
    "resume source 2:5", "[2, 3]", "5", "[read 0:1, map 1, read 1:2, map 2, read 1:3, map 2, read 2:4, map 3, read 2:5, map 3]",
    "source and mapper yield", "source 0:1", "resume source 0:1", "map 1", "resume map 1",
    "source 1:2", "resume source 1:2", "map 2", "resume map 2", "source 1:3", "resume source 1:3",
    "map 2", "resume map 2", "source 2:4", "resume source 2:4", "map 3", "resume map 3",
    "source 2:5", "resume source 2:5", "map 3", "resume map 3", "[2, 3]", "5", "[read 0:1, map 1, read 1:2, map 2, read 1:3, map 2, read 2:4, map 3, read 2:5, map 3]",
    "changing values", "[4, 7]", "5", "[read 0:1, map 1, read 1:2, map 3, read 1:3, map 4, read 2:4, map 6, read 2:5, map 7]",
    "changing values with suspension", "source 0:1", "resume source 0:1", "map 1",
    "resume map 1", "source 1:2", "resume source 1:2", "map 3", "resume map 3", "source 1:3",
    "resume source 1:3", "map 4", "resume map 4", "source 2:4", "resume source 2:4",
    "map 6", "resume map 6", "source 2:5", "resume source 2:5", "map 7", "resume map 7",
    "[4, 7]", "5", "[read 0:1, map 1, read 1:2, map 3, read 1:3, map 4, read 2:4, map 6, read 2:5, map 7]",
    "two maps", "Null does not implement 'toList'.", "0", "[]", "two filters", "Null does not implement 'toList'.",
    "0", "[]", "filter then skip and take", "Null does not implement 'toList'.",
    "0", "[]", "skip then filter and take", "Null does not implement 'toList'.",
    "0", "[]", "rejected values", "Null does not implement 'toList'.", "0", "[]",
    "second read fails", "source 0:1", "resume source 0:1", "map 1", "resume map 1",
    "source 1:2", "resume source 1:2", "map 2", "resume map 2", "source 1:3", "resume source 1:3",
    "repeat 1", "3", "[read 0:1, map 1, read 1:2, map 2, read 1:3]", "repeated explicit values",
    "source 0:1", "resume source 0:1", "source 1:2", "resume source 1:2", "source 1:3",
    "resume source 1:3", "source 1:4", "resume source 1:4", "[4, 5]", "4", "[read 0:1, read 1:2, read 1:3, read 1:4]",
    "position checks", "false", "true", "true", "0", "other consumers", "2", "5",
    "2,3", "10", "5", "15", "resume values", "input 0", "input 0", "input 1", "input 1",
    "input 2", "input 2", "[10, 11, 12]", "6",
  ])
}

///|
test "Wren 0.4.0 frozen stack-range output" {
  let source =
    #|var Events = []
    #|class Chain {
    #|  construct new() {}
    #|  static descend(n, obj) {
    #|    if (n == 0) return obj.value
    #|    return Chain.descend(n - 1, obj)
    #|  }
    #|  value { this + 7 }
    #|  +(x) {
    #|    Events.add(x)
    #|    return Fiber.yield(x)
    #|  }
    #|}
    #|var worker = Fiber.new {
    #|  var obj = Chain.new()
    #|  return [1,2].map { |x| Chain.descend(12, obj) + x }.toList
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call(10))
    #|System.print(worker.call(20))
    #|System.print(Events)
    #|var raw = "é" + String.fromByte(255) + "𐍈"
    #|System.print(raw.bytes.toList)
    #|System.print(raw.codePoints.toList)
    #|System.print(raw.indexOf("𐍈"))
    #|var section = raw[2..6]
    #|System.print(section.bytes.count)
    #|System.print(section.bytes.take(4).toList)
    #|System.print(String.fromByte(192)[0..0].bytes.count)
  expect_compatibility_regression(source, [
    "7", "7", "[11, 22]", "[7, 7]", "[195, 169, 255, 240, 144, 141, 136]", "[233, -1, 66376]",
    "3", "5", "[240, 144, 141, 136]", "2",
  ])
}
