var task0 = Fiber.new { "x".contains(42) }
System.print([0, task0.try()])
var task1 = Fiber.new { "x".startsWith(42) }
System.print([1, task1.try()])
var task2 = Fiber.new { "x".endsWith(42) }
System.print([2, task2.try()])
var task3 = Fiber.new { "x".indexOf(42) }
System.print([3, task3.try()])
var task4 = Fiber.new { "x".indexOf("x",true) }
System.print([4, task4.try()])
var task5 = Fiber.new { "x".indexOf("x",1.5) }
System.print([5, task5.try()])
var task6 = Fiber.new { "x".indexOf("x",2) }
System.print([6, task6.try()])
var task7 = Fiber.new { "".indexOf("",0) }
System.print([7, task7.try()])
var task8 = Fiber.new { String.fromCodePoint(true) }
System.print([8, task8.try()])
var task9 = Fiber.new { String.fromCodePoint(1.5) }
System.print([9, task9.try()])
var task10 = Fiber.new { String.fromCodePoint(-1) }
System.print([10, task10.try()])
var task11 = Fiber.new { String.fromCodePoint(1114112) }
System.print([11, task11.try()])
var task12 = Fiber.new { String.fromByte(true) }
System.print([12, task12.try()])
var task13 = Fiber.new { String.fromByte(1.5) }
System.print([13, task13.try()])
var task14 = Fiber.new { String.fromByte(-1) }
System.print([14, task14.try()])
var task15 = Fiber.new { String.fromByte(256) }
System.print([15, task15.try()])
var task16 = Fiber.new { "x"[true] }
System.print([16, task16.try()])
var task17 = Fiber.new { "x"[1.5] }
System.print([17, task17.try()])
var task18 = Fiber.new { "x"[2] }
System.print([18, task18.try()])
var task19 = Fiber.new { "x".bytes[true] }
System.print([19, task19.try()])
var task20 = Fiber.new { "x".codePoints[2] }
System.print([20, task20.try()])
var task21 = Fiber.new { "x".iterate(true) }
System.print([21, task21.try()])
var task22 = Fiber.new { "x".iterate(1.5) }
System.print([22, task22.try()])
var task23 = Fiber.new { "x".iterate(-1) }
System.print([23, task23.try()])
var task24 = Fiber.new { "x".iteratorValue(true) }
System.print([24, task24.try()])
var task25 = Fiber.new { "x".iteratorValue(-1) }
System.print([25, task25.try()])
var task26 = Fiber.new { "x" * true }
System.print([26, task26.try()])
var task27 = Fiber.new { "x" * -1 }
System.print([27, task27.try()])
var task28 = Fiber.new { "x".trim(null) }
System.print([28, task28.try()])
var task29 = Fiber.new { "x".split(null) }
System.print([29, task29.try()])
var task30 = Fiber.new { "x".split("") }
System.print([30, task30.try()])
var task31 = Fiber.new { "x".replace(null,"a") }
System.print([31, task31.try()])
var task32 = Fiber.new { "x".replace("a",null) }
System.print([32, task32.try()])
var task33 = Fiber.new { "x".replace("","a") }
System.print([33, task33.try()])
var task34 = Fiber.new { "x" + 1 }
System.print([34, task34.try()])
var task35 = Fiber.new { MapKeySequence.new(42).type.name }
System.print([35, task35.try()])
var task36 = Fiber.new { StringByteSequence.new(42).type.name }
System.print([36, task36.try()])
var task37 = Fiber.new { SkipSequence.new([],true).type.name }
System.print([37, task37.try()])
var task38 = Fiber.new { TakeSequence.new([],true).type.name }
System.print([38, task38.try()])
