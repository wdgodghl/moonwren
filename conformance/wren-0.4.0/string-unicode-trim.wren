for (pair in [["你好", "他"], ["é", "ø"], ["😀", "😁"], ["你", "ࠀ"]]) {
  var original = pair[0]
  for (result in [original.trim(pair[1]), original.trimStart(pair[1]), original.trimEnd(pair[1])]) {
    var values = {}
    values[result] = 42
    System.print(result.bytes.toList)
    System.print(result == original)
    System.print(values[original])
  }
}
var text = "你你A好好"
System.print(text.trim("你好"))
System.print(text.trimStart("你好"))
System.print(text.trimEnd("你好"))
System.print("😀éAé😀".trim("é😀"))
System.print("你好".trim(""))
System.print("你好".trim("你好").bytes.toList)
System.print(" 你好 ".trim())
var raw = "A" + String.fromByte(128) + String.fromByte(129) + "B"
System.print(raw.bytes.toList)
System.print(raw.count)
System.print(raw.codePoints.toList)
System.print(raw.map { |v| v.bytes.toList }.toList)
System.print(raw[0..-1].bytes.toList)
System.print(raw.trim("").bytes.toList)
var overlong = String.fromByte(192) + String.fromByte(160)
System.print(overlong.bytes.toList)
System.print(overlong.codePoints.toList)
System.print(overlong[0].bytes.toList)
for (point in [55296, 57343, 1114111]) {
  var value = String.fromCodePoint(point)
  System.print(value.bytes.toList)
  System.print(value.codePoints.toList)
}
var separator = String.fromByte(169)
System.print("AéB".split(separator).map { |v| v.bytes.toList }.toList)
System.print("AéB".replace(separator, "X").bytes.toList)
var surrogate = "A" + String.fromCodePoint(55317) + "B"
System.print(surrogate[0..-1].bytes.toList)
System.print(surrogate[-1..0].bytes.toList)
System.print(surrogate.trim("x").bytes.toList)
System.print(surrogate.split("x")[0].bytes.toList)
System.print(surrogate.replace("x", "y").bytes.toList)
