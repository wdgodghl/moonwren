var Saved = null
var Effects = 0
class Worker {
  construct new() {}
  value {
    Saved = Fiber.current
    Effects = Effects + 1
    return Fiber.suspend()
  }
}
var work = Fn.new {
  System.print(Worker.new().value)
  System.print(Effects)
}
