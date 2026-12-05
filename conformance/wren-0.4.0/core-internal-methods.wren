var attributes = ClassAttributes.new(42, "methods")
System.print(attributes.type == ClassAttributes)
System.print(attributes is ClassAttributes)
System.print(attributes.self)
System.print(attributes.methods)
System.print(attributes)
class Details is ClassAttributes {
  construct new(a, b) { super(a, b) }
}
System.print(Details.new("a", "b"))
#!tag
class Tagged {}
System.print(Tagged.attributes.type == ClassAttributes)
System.print(Tagged.attributes is ClassAttributes)
System.print(Tagged.attributes.self[null]["tag"])
class Console is System {
  construct new() {}
  static parent { super.supertype }
}
System.print(Console.supertype == System)
System.print(Console.new() is System)
System.print(Console.parent == System)
var list = []
System.print(list.addCore_(42) == list)
System.print(list)
var map = {}
System.print(map.addCore_("answer", 42) == map)
System.print(map["answer"])
System.writeString_("direct")
System.print(System.writeObject_(42))
System.print(" xxx ".trim_(" x", false, false).bytes.toList)
System.print(" xxx ".trim_(" x", true, false).bytes.toList)
System.print(" xxx ".trim_(" x", false, true).bytes.toList)
var values = [5, 2, 4, 1, 3]
System.print(values.partition_(0, 4, Fn.new { |a, b| a < b }))
System.print(values)
System.print(values.quicksort_(0, 4, Fn.new { |a, b| a < b }))
System.print(values)
class Compare {
  construct new() {}
  call(a, b) { a > b }
}
values.quicksort_(0, 4, Compare.new())
System.print(values)
var worker = Fiber.new {
  values.quicksort_(0, 4, Fn.new { |a, b|
    Fiber.yield("compare")
    return a < b
  })
  return values
}
while (!worker.isDone) System.print(worker.call())
