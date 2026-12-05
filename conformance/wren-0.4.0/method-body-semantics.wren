class Example {
  construct new() {
    _value = 42
  }
  inline { _value }
  multiline {
    _value
  }
  explicit {
    return _value
  }
  static multiline {
    42
  }
  +(other) {
    other
  }
  suspended {
    Fiber.yield("pause")
    _value
  }
}
var example = Example.new()
System.print(example.inline)
System.print(example.multiline)
System.print(example.explicit)
System.print(Example.multiline)
System.print(example + 1)
var worker = Fiber.new { example.suspended }
System.print(worker.call())
System.print(worker.call())
