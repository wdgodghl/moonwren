System.print([null].any { |x| x })
System.print([false, null].any { |x| x })
System.print([null, false].any { |x| x })
System.print([].any { |x| x })
System.print([].any(42))
System.print([false, 0, null].any { |x| x })
System.print([null, "", false].any { |x| x } == "")
System.print([null].any { |x| x } == null)
var calls = []
var token = {}
var result = [false, token, "unreached"].any { |x|
  calls.add(x)
  return x
}
System.print(Object.same(result, token))
System.print(calls.count)
System.print([].all { |x| x })
System.print([null].all { |x| x })
System.print([1, "last"].all { |x| x })

calls = []
var worker = Fiber.new {
  return [null, false, null].any { |x|
    calls.add(x)
    return Fiber.yield(x)
  }
}
System.print(worker.call())
System.print(worker.call(false))
System.print(worker.call(null))
System.print(worker.call(null))
System.print(worker.isDone)
System.print(calls)

calls = []
worker = Fiber.new {
  return [null, false, "unreached"].any { |x|
    calls.add(x)
    return Fiber.yield(x)
  }
}
System.print(worker.call())
result = worker.call(token)
System.print(Object.same(result, token))
System.print(calls.count)
System.print(worker.isDone)

worker = Fiber.new {
  return [false, null].map { |x|
    Fiber.yield("map")
    return x
  }.any { |x| x }
}
while (!worker.isDone) System.print(worker.call())

class Values is Sequence {
  construct new() {}
  iterate(cursor) {
    Fiber.yield("iterate")
    return cursor == null ? 0 : (cursor == 0 ? 1 : false)
  }
  iteratorValue(cursor) {
    Fiber.yield("value")
    return cursor == 0 ? false : null
  }
}
worker = Fiber.new { Values.new().any { |x| x } }
while (!worker.isDone) System.print(worker.call())

worker = Fiber.new {
  return [false, null].any { |x|
    Fiber.yield("first")
    return Fiber.yield("second")
  }
}
System.print(worker.call())
System.print(worker.call())
System.print(worker.call(false))
System.print(worker.call())
System.print(worker.call(null))
System.print(worker.isDone)
