var Events = []
class Chain {
  construct new() {}
  static descend(n, obj) {
    if (n == 0) return obj.value
    return Chain.descend(n - 1, obj)
  }
  value { this + 7 }
  +(x) {
    Events.add(x)
    return Fiber.yield(x)
  }
}
var worker = Fiber.new {
  var obj = Chain.new()
  return [1,2].map { |x| Chain.descend(12, obj) + x }.toList
}
System.print(worker.call())
System.print(worker.call(10))
System.print(worker.call(20))
System.print(Events)
var raw = "é" + String.fromByte(255) + "𐍈"
System.print(raw.bytes.toList)
System.print(raw.codePoints.toList)
System.print(raw.indexOf("𐍈"))
var section = raw[2..6]
System.print(section.bytes.count)
System.print(section.bytes.take(4).toList)
System.print(String.fromByte(192)[0..0].bytes.count)
