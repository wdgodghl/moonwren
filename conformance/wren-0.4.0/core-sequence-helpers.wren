class Callable {
  construct new() {}
  call(value) { value * 2 }
}
class Predicate {
  construct new() {}
  call(value) { value > 1 }
}
class Reducer {
  construct new() {}
  call(left, right) { left + right }
}
var source = [1, 2, 3]
var callable = Callable.new()
System.print(source.map(callable).toList)
System.print(source.where(Predicate.new()).toList)
System.print(source.reduce(0, Reducer.new()))
System.print([].each(42))
System.print([].all(42))
System.print([].any(42))
System.print([].count(42))
System.print([].map(42).count)
System.print([].where(42).count)
System.print(MapSequence.new(source, callable).toList)
System.print(WhereSequence.new(source, Predicate.new()).toList)
System.print(SkipSequence.new(source, 1.5).toList)
System.print(TakeSequence.new(source, 1.5).toList)
System.print(SkipSequence.new(source, -1).toList)
System.print(TakeSequence.new(source, -1).toList)
for (view in [source.map(callable), source.where(Predicate.new()), source.skip(1), source.take(1)]) {
  System.print(view.type.name)
  System.print(view.type.supertype.name)
}
System.print(source.map(callable) is MapSequence)
System.print(source.where(Predicate.new()) is WhereSequence)
System.print(source.skip(1) is SkipSequence)
System.print(source.take(1) is TakeSequence)
System.print(MapKeySequence.new({"one": 1}).toList)
System.print(MapValueSequence.new({"one": 1}).toList)
System.print(StringByteSequence.new("é").toList)
System.print(StringCodePointSequence.new("é").toList)
System.print("é".bytes.toString)
System.print("é".codePoints.toString)
for (task in [Fn.new { "x".trim(42) }, Fn.new { "x".trimStart(42) }, Fn.new { "x".trimEnd(42) }, Fn.new { "x".indexOf(42) }, Fn.new { "x".split("") }, Fn.new { "x".replace("", "x") }]) {
  System.print(Fiber.new(task).try())
}
class SuspendingCallable {
  construct new() {}
  call(value) {
    Fiber.yield(value)
    return value * 2
  }
}
var worker = Fiber.new {
  return source.map(SuspendingCallable.new()).toList
}
System.print(worker.call())
System.print(worker.call())
System.print(worker.call())
System.print(worker.call())
var constructed = Fiber.new { MapSequence.new(source, SuspendingCallable.new()).toList }
System.print(constructed.call())
System.print(constructed.call())
System.print(constructed.call())
System.print(constructed.call())
class Limit {
  construct new(value) { _value = value }
  >(other) {
    Fiber.yield(_value)
    return _value > other
  }
  -(other) { Limit.new(_value - other) }
}
var customLimit = Fiber.new { SkipSequence.new(source, Limit.new(2)).toList }
System.print(customLimit.call())
System.print(customLimit.call())
System.print(customLimit.call())
System.print(customLimit.call())
