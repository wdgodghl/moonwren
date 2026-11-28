var effects = 0
var inner = Fiber.new {
  effects = effects + 1
  var value = Fiber.suspend()
  return value
}
var outer = Fiber.new { System.print(inner.call()) }
outer.call()
System.print("root resumed")
System.print(effects)
