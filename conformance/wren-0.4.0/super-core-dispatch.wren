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
