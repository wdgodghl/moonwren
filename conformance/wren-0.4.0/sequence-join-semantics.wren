System.print([].join(42))
System.print([1].join(42))
System.print(Fiber.new { [1, 2].join(42) }.try())
var raw = String.fromByte(255)
var separator = String.fromByte(254)
System.print([raw, "é"].join(separator).bytes.toList)
System.print([raw].toString.bytes.toList)
System.print(MapEntry.new(raw, separator).toString.bytes.toList)
System.print({raw: separator}.toString.bytes.toList)
class Item {
  construct new(number) { _number = number }
  toString {
    Fiber.yield(_number)
    return String.fromByte(255)
  }
}
var worker = Fiber.new { [Item.new(1), Item.new(2)].join(separator).bytes.toList }
while (!worker.isDone) System.print(worker.call())
var events = []
class Inspect {
  construct new() {}
  toString {
    events.add("formatted")
    return "value"
  }
}
System.print(Fiber.new { [1, Inspect.new()].join(42) }.try())
System.print(events)
class Invalid {
  construct new() {}
  toString { 42 }
}
System.print(Fiber.new { [Invalid.new()].join() }.try())
var mapped = {"key": Item.new(3)}
worker = Fiber.new { mapped.join() }
while (!worker.isDone) System.print(worker.call())
