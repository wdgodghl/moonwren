var root = Fiber.current
var worker = Fiber.new {
  root.transfer("back")
  System.print("worker resumed")
}
System.print(worker.call())
var retry = Fiber.new { worker.call() }
System.print(retry.try())
var inner = Fiber.new { root.transfer("through outer") }
var outer = Fiber.new { inner.call() }
System.print(outer.call())
var detached = Fiber.new { System.print("detached completed") }
detached.transfer()
System.print("unreachable root")
