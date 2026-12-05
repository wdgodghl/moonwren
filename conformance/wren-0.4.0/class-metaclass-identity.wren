class A { construct new() {} }
class B is A { construct new() { super() } }
System.print(B is A)
System.print(A is A.type)
System.print(A.new() is A.type)
System.print(A.new() is A)
System.print(B.new() is A)
System.print(A.type.supertype.name)
System.print(A.type.type.name)
System.print(A.type is Class)
System.print(System.type.name)
System.print(System is System.type)
System.print(Num is Num.type)
var make = Fn.new {
  class Repeated {}
  return Repeated
}
var First = make.call()
var Second = make.call()
System.print(First == Second)
System.print(First.type == Second.type)
System.print(First.type.name)
var names = {}
names[First.type] = 40
names[Second.type] = 2
System.print(names.count)
System.print(names[First.type] + names[Second.type])
