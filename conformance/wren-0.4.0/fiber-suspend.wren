var worker = Fiber.new {
  var nested = Fn.new {
    System.print("before")
    Fiber.suspend()
    System.print("unreachable nested")
  }
  nested.call()
  System.print("unreachable worker")
}
System.print(worker.call())
System.print("unreachable root")
