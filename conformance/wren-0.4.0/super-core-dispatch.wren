class Parent {
  construct new() {}
}
class Child is Parent {
  construct new() { super() }
  text { super.toString }
  kind { super.type }
}
var child = Child.new()
System.print(Fiber.new { child.text }.try())
System.print(Fiber.new { child.kind.name }.try())
class Numbers is Sequence {
  construct new() {}
  iterate(cursor) { cursor ? null : 1 }
  iteratorValue(cursor) { 42 }
  isEmpty { super.isEmpty }
  mapped { super.map(Fn.new { |n| n * 2 }).toList }
}
System.print(Fiber.new { Numbers.new().isEmpty }.try())
System.print(Fiber.new { Numbers.new().mapped }.try())
class Root {
  construct new() {}
  kind { super.type }
  static label { super.name }
}
System.print(Fiber.new { Root.new().kind.name }.try())
System.print(Fiber.new { Root.label }.try())
class Suspending is Sequence {
  construct new() {}
  iterate(cursor) {
    Fiber.yield("iterate")
    return cursor ? null : 1
  }
  iteratorValue(cursor) {
    Fiber.yield("value")
    return 42
  }
  count { super.count }
  isEmpty { super.isEmpty }
  toList { super.toList }
  each(callback) { super.each(callback) }
}
var worker = Fiber.new {
  var sequence = Suspending.new()
  System.print(sequence.count)
  System.print(sequence.isEmpty)
  System.print(sequence.toList)
  sequence.each { |n| Fiber.yield(n) }
  return "done"
}
while (!worker.isDone) System.print(worker.call())
