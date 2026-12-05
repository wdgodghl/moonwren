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
  expect_compatibility_regression(source, [
    "instance of Child", "Child", "false", "[84]", "Root", "Root",
  ])
}
