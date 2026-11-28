var missing = 9
class Thing {
  construct new() {}
  read { missing }
  write { missing = 5 }
  paused { Fiber.yield("getter") }
  paused=(value) { Fiber.yield(value) }
  work {
    System.print(paused)
    paused = "setter"
  }
}
System.print(Fiber.new { Thing.new().read }.try() is String)
System.print(Fiber.new { Thing.new().write }.try() is String)
System.print(missing)
var worker = Fiber.new { Thing.new().work }
System.print(worker.call())
System.print(worker.call("resumed"))
worker.call()
class Captured {
  construct new() {}
  make {
    var local = 40
    return Fn.new { local = local + 1 }
  }
}
var captured = Captured.new().make
System.print(captured.call())
System.print(captured.call())
