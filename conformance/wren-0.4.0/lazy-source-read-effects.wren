class Probe is Sequence {
  construct new(events, changing, yielding, failOnRepeat) {
    _events = events
    _changing = changing
    _yielding = yielding
    _failOnRepeat = failOnRepeat
    _reads = 0
    _previous = null
  }
  reads { _reads }
  iterate(cursor) { cursor == null ? 0 : (cursor < 2 ? cursor + 1 : false) }
  iteratorValue(cursor) {
    _reads = _reads + 1
    var read = _reads
    _events.add("read %(cursor):%(read)")
    if (_yielding) {
      Fiber.yield("source %(cursor):%(read)")
      Fiber.yield("resume source %(cursor):%(read)")
    }
    if (_failOnRepeat && _previous == cursor) Fiber.abort("repeat %(cursor)")
    _previous = cursor
    return _changing ? cursor + read : cursor + 1
  }
}

var run = Fn.new { |label, pipeline, changing, yielding, mapYielding, failOnRepeat|
  System.print(label)
  var events = []
  var source = Probe.new(events, changing, yielding, failOnRepeat)
  var worker = Fiber.new {
    var mapped = source.map { |value|
      events.add("map %(value)")
      if (mapYielding) {
        Fiber.yield("map %(value)")
        Fiber.yield("resume map %(value)")
      }
      return value
    }
    return pipeline.call(mapped).toList
  }
  while (!worker.isDone) System.print(worker.try())
  System.print(source.reads)
  System.print(events)
}
var filter = Fn.new { |values| values.where { |x| x > 1 } }
run.call("plain", filter, false, false, false, false)
run.call("source yields", filter, false, true, false, false)
run.call("source and mapper yield", filter, false, true, true, false)
run.call("changing values", filter, true, false, false, false)
run.call("changing values with suspension", filter, true, true, true, false)
run.call("two maps", Fn.new { |values|
  values.map { |x| x }.where { |x| x > 1 }
}, false, true, true, false)
run.call("two filters", Fn.new { |values|
  values.where { |x| x > 0 }.where { |x| x > 1 }
}, false, true, true, false)
run.call("filter then skip and take", Fn.new { |values|
  values.where { |x| x > 1 }.skip(0).take(2)
}, false, true, true, false)
run.call("skip then filter and take", Fn.new { |values|
  values.skip(1).where { |x| x > 1 }.take(2)
}, false, true, true, false)
run.call("rejected values", Fn.new { |values|
  values.where { |x| false }
}, false, true, true, false)
run.call("second read fails", filter, false, true, true, true)

var events = []
var source = Probe.new(events, true, true, false)
var worker = Fiber.new {
  var selected = source.map { |x| x }.where { |x| x > 1 }
  var cursor = selected.iterate(null)
  var first = selected.iteratorValue(cursor)
  var second = selected.iteratorValue(cursor)
  return [first, second]
}
System.print("repeated explicit values")
while (!worker.isDone) System.print(worker.call())
System.print(source.reads)
System.print(events)

source = Probe.new([], false, false, false)
var positioned = source.map { |x| Fiber.abort("position must not map") }
System.print("position checks")
System.print(positioned.skip(1).take(1).isEmpty)
System.print(positioned.skip(3).isEmpty)
System.print(positioned.take(0).isEmpty)
System.print(source.reads)

source = Probe.new([], false, false, false)
var all = source.map { |x| x }.where { |x| x > 1 }
System.print("other consumers")
System.print(all.count)
System.print(source.reads)
System.print(all.join(","))
System.print(source.reads)
System.print(all.reduce(0) { |a, b| a + b })
System.print(source.reads)

class Resumed is Sequence {
  construct new() { _reads = 0 }
  reads { _reads }
  iterate(cursor) { cursor == null ? 0 : (cursor < 2 ? cursor + 1 : false) }
  iteratorValue(cursor) {
    _reads = _reads + 1
    var input = Fiber.yield("input %(cursor)")
    return cursor + input
  }
}
var resumed = Resumed.new()
worker = Fiber.new { resumed.map { |x| x }.where { |x| x > 1 }.toList }
System.print("resume values")
while (!worker.isDone) System.print(worker.call(10))
System.print(resumed.reads)
