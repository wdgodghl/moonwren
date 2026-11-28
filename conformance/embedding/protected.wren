var worker = Fiber.new {
  Fiber.suspend()
  Fiber.abort("later")
}
System.print(worker.try())
System.print("root completed")
