var list = [1, 2]
var seen = []
for (value in list) {
  seen.add(value)
  if (value == 1) list.add(3)
}
System.print(seen)
var map = {"a": 1}
var keys = map.keys
var values = map.values
map["a"] = 42
map["b"] = 2
System.print(keys.count)
System.print(values.contains(42))
System.print(keys.type.name)
System.print(values.type.name)
System.print(keys is MapKeySequence)
System.print(values is MapValueSequence)
System.print(MapKeySequence.supertype.name)
System.print(MapValueSequence.supertype.name)
map.remove("b")
System.print(keys.count)
map.clear()
System.print(keys.count)
System.print(values.count)
