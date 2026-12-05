foreign class Resource {}
System.print(Resource.name)
System.print(Fiber.new {
  class Child is Resource {}
}.try())
System.print(Fiber.new {
  foreign class Child is MapEntry {}
}.try())
class Fields {
  stored { _stored }
}
System.print(Fiber.new {
  foreign class Child is Fields {}
}.try())
foreign class Stateless is Object {}
System.print(Stateless.supertype == Object)
class Parent {
  static value { 42 }
  static method() { 42 }
}
class Child is Parent {
  static value { super.value }
  static method() { super.method() }
  static kind { super.type }
}
System.print(Fiber.new { Child.value }.try())
System.print(Fiber.new { Child.method() }.try())
System.print(Child.kind == Child.type)
