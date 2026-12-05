class Mapping is MapSequence {
  construct new(source, callback) { super(source, callback) }
  iteratorValue(cursor) { super.iteratorValue(cursor) + 1 }
}
var mapping = Mapping.new([1,2], Fn.new { |value| value * 2 })
System.print(mapping.toList)
System.print(mapping is MapSequence)
System.print(mapping is Sequence)
System.print(Mapping.supertype == MapSequence)
class Filtering is WhereSequence {
  construct new(source, callback) { super(source, callback) }
}
System.print(Filtering.new([1,2,3], Fn.new { |value| value > 1 }).toList)
class Skipping is SkipSequence {
  construct new(source, count) { super(source, count) }
}
System.print(Skipping.new([1,2,3], 1).toList)
class Taking is TakeSequence {
  construct new(source, count) { super(source, count) }
}
System.print(Taking.new([1,2,3], 2).toList)
class ByteView is StringByteSequence {
  construct new(source) { super(source) }
  count { super.count + 1 }
}
var bytes = ByteView.new("é")
System.print(bytes.toList)
System.print(bytes[1])
System.print(bytes.count)
System.print(bytes is StringByteSequence)
class PointView is StringCodePointSequence {
  construct new(source) { super(source) }
}
System.print(PointView.new("é").toList)
class Keys is MapKeySequence {
  construct new(source) { super(source) }
}
class Values is MapValueSequence {
  construct new(source) { super(source) }
}
var map = {"a": 40}
var keys = Keys.new(map)
var values = Values.new(map)
map["b"] = 2
System.print(keys.count)
System.print(keys.contains("b"))
System.print(values.reduce(0) { |left, right| left + right })
class Entry is MapEntry {
  construct new(key, value) { super(key, value) }
}
var entry = Entry.new("x", 42)
System.print(entry.key)
System.print(entry.value)
System.print(entry)
System.print(entry is MapEntry)
class Plain is Object { construct new() {} }
System.print(Plain.new() is Object)
class SuspendingMap is MapSequence {
  construct new(source, callback) { super(source, callback) }
  iteratorValue(cursor) {
    var value = super.iteratorValue(cursor)
    Fiber.yield(value)
    return value + 1
  }
}
var worker = Fiber.new {
  return SuspendingMap.new([1,2], Fn.new { |value| value * 2 }).toList
}
System.print(worker.call())
System.print(worker.call())
System.print(worker.call())
