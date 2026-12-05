///|
fn expect_fiber_output(source : String, expected : Array[String]) -> Unit raise {
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, expected)
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
test "a yielding while condition is evaluated afresh after each iteration" {
  let source =
    #|var worker = Fiber.new {
    #|  var index = 0
    #|  while (Fiber.yield(index) < 3) { index = index + 1 }
    #|  return "done"
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call(0))
    #|System.print(worker.call(0))
    #|System.print(worker.call(3))
  expect_fiber_output(source, ["0", "1", "2", "done"])
}

///|
test "for iterations retain distinct captured cells across yields" {
  let source =
    #|var closures = []
    #|var worker = Fiber.new {
    #|  for (i in 1..3) {
    #|    closures.add(Fn.new { i })
    #|    Fiber.yield(i)
    #|  }
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|System.print(worker.call())
    #|worker.call()
    #|for (closure in closures) System.print(closure.call())
  expect_fiber_output(source, ["1", "2", "3", "1", "2", "3"])
}

///|
test "long non-suspending loops use bounded host stack space" {
  let source =
    #|var total = 0
    #|for (i in 0...20000) { total = total + 1 }
    #|var count = 0
    #|while (count < 20000) { count = count + 1 }
    #|System.print(total + count)
  match @moonwren.run_with_limit(source, 1000000) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, ["40000"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
test "Fiber.new is lazy and call completes with a result" {
  let source = "var ran = false\n" +
    "var fiber = Fiber.new {\n ran = true\n return 42\n}\n" +
    "System.print(ran)\n" +
    "System.print(fiber.isDone)\n" +
    "System.print(fiber.call())\n" +
    "System.print(ran)\n" +
    "System.print(fiber.isDone)\n"
  expect_fiber_output(source, ["false", "false", "42", "true", "true"])
}

///|
test "Fiber.yield returns values and receives resume values" {
  let source = "var fiber = Fiber.new { |first|\n" +
    "  System.print(first)\n" +
    "  var resumed = Fiber.yield(\"paused\")\n" +
    "  System.print(resumed)\n" +
    "  return resumed + \"!\"\n" +
    "}\n" +
    "System.print(fiber.call(\"start\"))\n" +
    "System.print(fiber.isDone)\n" +
    "System.print(fiber.call(\"resume\"))\n" +
    "System.print(fiber.isDone)\n"
  expect_fiber_output(source, [
    "start", "paused", "false", "resume", "resume!", "true",
  ])
}

///|
test "yield continuations support nested and repeated expressions" {
  let source = "var nested = Fiber.new { System.print(Fiber.yield(\"ready\")) }\n" +
    "System.print(nested.call())\n" +
    "nested.call(\"continued\")\n" +
    "var repeated = Fiber.new {\n" +
    "  return Fiber.yield(\"left\") + Fiber.yield(\"right\")\n" +
    "}\n" +
    "System.print(repeated.call())\n" +
    "System.print(repeated.call(20))\n" +
    "System.print(repeated.call(22))\n"
  expect_fiber_output(source, ["ready", "continued", "left", "right", "42"])
}

///|
test "Fiber.current identifies the active fiber" {
  let source = "var main = Fiber.current\n" +
    "System.print(main.type.name)\n" +
    "var fiber = Fiber.new { System.print(Object.same(Fiber.current, fiber)) }\n" +
    "fiber.call()\n" +
    "System.print(Object.same(Fiber.current, main))\n"
  expect_fiber_output(source, ["Fiber", "true", "true"])
}

///|
test "Fiber.try captures aborts and exposes error state" {
  let source = "var fiber = Fiber.new { Fiber.abort(\"boom\") }\n" +
    "System.print(fiber.try())\n" +
    "System.print(fiber.error)\n" +
    "System.print(fiber.isDone)\n"
  expect_fiber_output(source, ["boom", "boom", "true"])
}

///|
test "Fiber.suspend stops the current execution before the caller continues" {
  let source = "var fiber = Fiber.new {\n" +
    "  var resumed = Fiber.suspend()\n" +
    "  return resumed\n" +
    "}\n" +
    "System.print(fiber.call())\n" +
    "System.print(fiber.call(42))\n"
  expect_fiber_output(source, [])
}

///|
test "a nested suspended Fiber remains resumable from the host" {
  let vm = @moonwren.Vm::new(
    @moonwren.VmLimits::standard(100000),
    fn(_, name) { @moonwren.ModuleLoadFailed(name) },
    [],
    [],
  )
  let source =
    #|var effects = 0
    #|var inner = Fiber.new {
    #|  effects = effects + 1
    #|  var value = Fiber.suspend()
    #|  return value
    #|}
    #|var outer = Fiber.new { System.print(inner.call()) }
    #|outer.call()
    #|System.print("root resumed")
  match vm.interpret("main", source) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, [])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let inner = match vm.capture("main", "inner") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  match vm.call_method(inner, "transfer", [@moonwren.Value::number(42)]) {
    @moonwren.ProgramCompleted(_, output) =>
      assert_eq(output, ["42", "root resumed"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  match vm.read("main", "effects") {
    @moonwren.ProgramCompleted(value, _) =>
      assert_eq(value, @moonwren.Value::number(1))
    _ => fail("effects must remain available")
  }
  vm.close()
}

///|
test "host transfer resumes a suspended root and preserves its identity" {
  let vm = @moonwren.Vm::new(
    @moonwren.VmLimits::standard(100000),
    fn(_, name) { @moonwren.ModuleLoadFailed(name) },
    [],
    [],
  )
  match
    vm.interpret(
      "first", "var root = Fiber.current\nSystem.print(Fiber.suspend())\n",
    ) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, [])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let root = match vm.capture("first", "root") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  match vm.call_method(root, "call", []) {
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].message, "Cannot call root fiber.")
    _ => fail("a root must be resumed with transfer")
  }
  match vm.interpret("second", "var other = Fiber.current\n") {
    @moonwren.ProgramCompleted(_, _) => ()
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  match vm.call_method(root, "transfer", [@moonwren.Value::number(42)]) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, ["42"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  match vm.get(root, "isDone") {
    @moonwren.ProgramCompleted(value, _) =>
      assert_eq(value, @moonwren.Value::bool(true))
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  vm.close()
}

///|
test "try protects a suspended child when a later host transfer raises an error" {
  let vm = @moonwren.Vm::new(
    @moonwren.VmLimits::standard(100000),
    fn(_, name) { @moonwren.ModuleLoadFailed(name) },
    [],
    [],
  )
  let source =
    #|var worker = Fiber.new {
    #|  Fiber.suspend()
    #|  Fiber.abort("later")
    #|}
    #|System.print(worker.try())
    #|System.print("root completed")
  match vm.interpret("main", source) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, [])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let worker = match vm.capture("main", "worker") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  match vm.call_method(worker, "call", []) {
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].message, "Fiber has already been called.")
    _ => fail("suspend must preserve the existing caller")
  }
  match vm.call_method(worker, "transfer", []) {
    @moonwren.ProgramCompleted(_, output) =>
      assert_eq(output, ["later", "root completed"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  vm.close()
}

///|
test "a host-invoked function retains its root when suspended inside a getter" {
  let vm = @moonwren.Vm::new(
    @moonwren.VmLimits::standard(100000),
    fn(_, name) { @moonwren.ModuleLoadFailed(name) },
    [],
    [],
  )
  let source =
    #|var Saved = null
    #|var Effects = 0
    #|class Worker {
    #|  construct new() {}
    #|  value {
    #|    Saved = Fiber.current
    #|    Effects = Effects + 1
    #|    return Fiber.suspend() + 2
    #|  }
    #|}
    #|var work = Fn.new { System.print(Worker.new().value) }
  match vm.interpret("main", source) {
    @moonwren.ProgramCompleted(_, _) => ()
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let work = match vm.capture("main", "work") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  match vm.call(work, []) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, [])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let saved = match vm.capture("main", "Saved") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  ignore(vm.collect_garbage())
  match vm.call_method(saved, "transfer", [@moonwren.Value::number(40)]) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, ["42"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  match vm.read("main", "Effects") {
    @moonwren.ProgramCompleted(value, _) =>
      assert_eq(value, @moonwren.Value::number(1))
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  vm.close()
}

///|
test "Fiber.try preserves an abort object's identity across a nested call" {
  let source =
    #|var payload = ["abort"]
    #|var worker = Fiber.new {
    #|  var helper = Fn.new { Fiber.abort(payload) }
    #|  helper.call()
    #|}
    #|System.print(Object.same(worker.try(), payload))
    #|System.print(Object.same(worker.error, payload))
    #|class Marker {
    #|  construct new() {}
    #|  toString { Fiber.abort("must not format an abort payload") }
    #|}
    #|var marker = Marker.new()
    #|var marked = Fiber.new { Fiber.abort(marker) }
    #|System.print(Object.same(marked.try(), marker))
    #|var broken = Fiber.new { 1.noSuchMethod() }
    #|System.print(broken.try() is String)
  expect_fiber_output(source, ["true", "true", "true", "true"])
}

///|
test "Fiber.abort null is a no-op" {
  let source = "var fiber = Fiber.new {\n Fiber.abort(null)\n return 42\n}\n" +
    "System.print(fiber.call())\n"
  expect_fiber_output(source, ["42"])
}

///|
test "transferError from the root aborts without executing either continuation" {
  let source = "var fiber = Fiber.new { System.print(42) }\n" +
    "fiber.transferError(\"cancelled\")\n" +
    "System.print(\"unreachable\")\n"
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(_, _) => fail("transferError must abort")
    @moonwren.ProgramFailed(issues, output) => {
      assert_eq(output, [])
      assert_eq(issues[0].code, @moonwren.FiberAborted)
      assert_eq(issues[0].message, "cancelled")
    }
  }
}

///|
test "transferError delivers the original value to a suspended try target" {
  let source =
    #|var payload = []
    #|var guarded = null
    #|var sender = Fiber.new {
    #|  guarded.transferError(payload)
    #|  System.print("unreachable sender")
    #|}
    #|guarded = Fiber.new {
    #|  sender.transfer()
    #|  System.print("unreachable guarded")
    #|}
    #|System.print(Object.same(guarded.try(), payload))
    #|System.print(Object.same(guarded.error, payload))
    #|System.print(guarded.isDone)
    #|System.print(sender.isDone)
  expect_fiber_output(source, ["true", "true", "true", "false"])
}

///|
test "transferError(null) resumes the target as a transfer" {
  let source =
    #|var root = Fiber.current
    #|var target = Fiber.new { |input|
    #|  System.print(input)
    #|  root.transfer("back")
    #|}
    #|System.print(target.transferError(null))
  expect_fiber_output(source, ["null", "back"])
}

///|
test "transfer to the main fiber suspends and later resumes" {
  let source = "var main = Fiber.current\n" +
    "var fiber = Fiber.new { |initial|\n" +
    "  System.print(initial)\n" +
    "  var resumed = main.transfer(\"back\")\n" +
    "  System.print(resumed)\n" +
    "  return \"done\"\n" +
    "}\n" +
    "System.print(fiber.transfer(\"start\"))\n" +
    "System.print(fiber.transfer(\"again\"))\n"
  expect_fiber_output(source, ["start", "back", "again"])
}

///|
test "fibers can call other fibers without losing active identity" {
  let source = "var inner = Fiber.new {\n" +
    "  System.print(Fiber.current.type.name)\n" +
    "  return 40\n" +
    "}\n" +
    "var outer = Fiber.new { inner.call() + 2 }\n" +
    "System.print(outer.call())\n"
  expect_fiber_output(source, ["Fiber", "42"])
}

///|
test "Fiber.new rejects functions with more than one parameter" {
  match @moonwren.run("Fiber.new { |a, b| a + b }\n") {
    @moonwren.ProgramCompleted(_, _) => fail("two parameter fiber should fail")
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].code, @moonwren.InvalidArity)
  }
}

///|
test "completed and aborted fibers cannot be resumed" {
  let completed = "var fiber = Fiber.new { 42 }\nfiber.call()\nfiber.call()\n"
  match @moonwren.run(completed) {
    @moonwren.ProgramCompleted(_, _) =>
      fail("completed fiber should not resume")
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].code, @moonwren.InvalidFiberState)
  }
  let aborted = "var fiber = Fiber.new { Fiber.abort(\"stop\") }\n" +
    "fiber.try()\n" +
    "fiber.call()\n"
  match @moonwren.run(aborted) {
    @moonwren.ProgramCompleted(_, _) => fail("aborted fiber should not resume")
    @moonwren.ProgramFailed(issues, _) =>
      assert_eq(issues[0].code, @moonwren.InvalidFiberState)
  }
}

///|
test "fibers preserve block scopes across suspension" {
  let source = "var fiber = Fiber.new {\n" +
    "  {\n var local = 40\n" +
    "    var resumed = Fiber.yield(\"block\")\n" +
    "    System.print(local + resumed)\n" +
    "  }\n" +
    "  return \"done\"\n" +
    "}\n" +
    "System.print(fiber.call())\n" +
    "System.print(fiber.call(2))\n"
  expect_fiber_output(source, ["block", "42", "done"])
}

///|
test "fibers suspend in conditional branches" {
  let source = "var fiber = Fiber.new {\n |enabled|\n" +
    "  if (enabled) {\n" +
    "    var value = Fiber.yield(\"if\")\n" +
    "    return value\n" +
    "  } else {\n return \"disabled\" \n}\n" +
    "}\n" +
    "System.print(fiber.call(true))\n" +
    "System.print(fiber.call(\"resumed\"))\n"
  expect_fiber_output(source, ["if", "resumed"])
}

///|
test "fibers resume while and for loops without replaying iterations" {
  let source = "var whileFiber = Fiber.new {\n" +
    "  var index = 0\n" +
    "  while (index < 3) {\n" +
    "    index = index + 1\n" +
    "    Fiber.yield(index)\n" +
    "  }\n" +
    "  return index\n" +
    "}\n" +
    "System.print(whileFiber.call())\n" +
    "System.print(whileFiber.call())\n" +
    "System.print(whileFiber.call())\n" +
    "System.print(whileFiber.call())\n" +
    "var forFiber = Fiber.new {\n" +
    "  for (item in [4, 5]) { Fiber.yield(item) }\n" +
    "  return 6\n" +
    "}\n" +
    "System.print(forFiber.call())\n" +
    "System.print(forFiber.call())\n" +
    "System.print(forFiber.call())\n"
  expect_fiber_output(source, ["1", "2", "3", "3", "4", "5", "6"])
}

///|
test "fibers preserve suspension inside called functions" {
  let source = "var worker = Fn.new {\n |base|\n" +
    "  {\n var local = base + 1\n" +
    "    var first = Fiber.yield(\"from function\")\n" +
    "    var second = Fiber.yield(local + first)\n" +
    "    return second\n" +
    "  }\n" +
    "}\n" +
    "var fiber = Fiber.new {\n" +
    "  var value = worker.call(40)\n" +
    "  return value + 1\n" +
    "}\n" +
    "System.print(fiber.call())\n" +
    "System.print(fiber.call(1))\n" +
    "System.print(fiber.call(41))\n"
  expect_fiber_output(source, ["from function", "42", "42"])
}

///|
test "called functions keep the visible fiber identity" {
  let source = "var current = null\n" +
    "var helper = Fn.new {\n" +
    "  current = Fiber.current\n" +
    "  Fiber.yield(\"pause\")\n" +
    "  return 7\n" +
    "}\n" +
    "var fiber = Fiber.new { helper.call() }\n" +
    "System.print(fiber.call())\n" +
    "System.print(Object.same(current, fiber))\n" +
    "System.print(fiber.call())\n"
  expect_fiber_output(source, ["pause", "true", "7"])
}

///|
test "fibers suspend and resume through Sequence each callbacks" {
  let source = "var worker = Fiber.new {\n" +
    "  (1..3).each(Fn.new { |number| Fiber.yield(number * 2) })\n" +
    "  return \"done\"\n" +
    "}\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call())\n"
  expect_fiber_output(source, ["2", "4", "6", "done"])
}

///|
test "fibers suspend through instance static methods and getters" {
  let source = "class Worker {\n" +
    "  construct new() {}\n" +
    "  run(value) {\n" +
    "    System.print(\"method-before\")\n" +
    "    var resumed = Fiber.yield(value)\n" +
    "    System.print(\"method-after\")\n" +
    "    return resumed + 1\n" +
    "  }\n" +
    "  answer {\n return Fiber.yield(20) + 2 \n}\n" +
    "  static twice(value) {\n return Fiber.yield(value) * 2 \n}\n" +
    "}\n" +
    "var worker = Fiber.new {\n" +
    "  var instance = Worker.new()\n" +
    "  var first = 1 + instance.run(10) * 2\n" +
    "  var second = instance.answer\n" +
    "  var third = Worker.twice(30)\n" +
    "  return first + second + third\n" +
    "}\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call(3))\n" +
    "System.print(worker.call(4))\n" +
    "System.print(worker.call(5))\n"
  expect_fiber_output(source, [
    "method-before", "10", "method-after", "20", "30", "25",
  ])
}

///|
test "nested Fiber calls do not replay completed arguments" {
  let source = "var sideEffects = 0\n" +
    "var pause = Fn.new {|value| Fiber.yield(value) }\n" +
    "var worker = Fiber.new {\n" +
    "  sideEffects = sideEffects + 1\n" +
    "  var result = [sideEffects, pause.call(7), sideEffects]\n" +
    "  return result\n" +
    "}\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call(9))\n" +
    "System.print(sideEffects)\n"
  expect_fiber_output(source, ["7", "[1, 9, 1]", "1"])
}

///|
test "fibers suspend through operator and subscript methods" {
  let source = "class Yielding {\n" +
    "  construct new() {}\n" +
    "  +(right) {\n return Fiber.yield(\"operator\") + right \n}\n" +
    "  [index] {\n return Fiber.yield(\"get\") + index \n}\n" +
    "  [index]=(value) {\n return Fiber.yield(\"set\") + index + value \n}\n" +
    "}\n" +
    "var fiber = Fiber.new {\n" +
    "  var object = Yielding.new()\n" +
    "  var first = object + 2\n" +
    "  var second = object[3]\n" +
    "  var third = object[4] = 5\n" +
    "  return first + second + third\n" +
    "}\n" +
    "System.print(fiber.call())\n" +
    "System.print(fiber.call(10))\n" +
    "System.print(fiber.call(20))\n" +
    "System.print(fiber.call(30))\n"
  expect_fiber_output(source, ["operator", "get", "set", "74"])
}

///|
test "fiber sequence predicates resume callback state" {
  let source = "var fiber = Fiber.new {\n" +
    "  var all = [1, 2].all {|n|\n Fiber.yield(\"all%(n)\")\n return n > 0\n }\n" +
    "  var any = [1, 2, 3].any {|n|\n Fiber.yield(\"any%(n)\")\n return n == 2\n }\n" +
    "  var count = [1, 2, 3].count {|n|\n Fiber.yield(\"count%(n)\")\n return n > 1\n }\n" +
    "  return \"%(all)|%(any)|%(count)\"\n" +
    "}\n" +
    "while (!fiber.isDone) { System.print(fiber.call()) }\n"
  expect_fiber_output(source, [
    "all1", "all2", "any1", "any2", "count1", "count2", "count3", "true|true|2",
  ])
}

///|
test "fiber reduce callbacks preserve accumulator and resume position" {
  let source = "var worker = Fiber.new {\n" +
    "  var result = (1..3).reduce { |acc, n|\n" +
    "    System.print(\"before %(acc),%(n)\")\n" +
    "    var resumed = Fiber.yield(acc + n)\n" +
    "    System.print(\"after %(resumed)\")\n" +
    "    return resumed\n" +
    "  }\n" +
    "  return result\n" +
    "}\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call(30))\n" +
    "System.print(worker.call(300))\n"
  expect_fiber_output(source, [
    "before 1,2", "3", "after 30", "before 30,3", "33", "after 300", "300",
  ])
}

///|
test "fiber seeded reduce callbacks resume without replaying effects" {
  let source = "var effects = 0\n" +
    "var worker = Fiber.new {\n" +
    "  return [1, 2].reduce(10) { |acc, n|\n" +
    "    effects = effects + 1\n" +
    "    var resumed = Fiber.yield(acc + n)\n" +
    "    return resumed\n" +
    "  }\n" +
    "}\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call(20))\n" +
    "System.print(worker.call(30))\n" +
    "System.print(effects)\n"
  expect_fiber_output(source, ["11", "22", "30", "2"])
}

///|
test "lazy map callbacks resume while materializing toList" {
  let source = "var worker = Fiber.new {\n" +
    "  var result = (1..2).map { |n|\n" +
    "    System.print(\"before %(n)\")\n" +
    "    var resumed = Fiber.yield(n * 10)\n" +
    "    System.print(\"after %(resumed)\")\n" +
    "    return resumed\n" +
    "  }.toList\n" +
    "  return result.join(\",\")\n" +
    "}\n" +
    "System.print(worker.call())\n" +
    "System.print(worker.call(100))\n" +
    "System.print(worker.call(200))\n"
  expect_fiber_output(source, [
    "before 1", "10", "after 100", "before 2", "20", "after 200", "100,200",
  ])
}

///|
test "nested lazy transformations suspend through for iteration" {
  let source = "var worker = Fiber.new {\n" +
    "  var values = (1..4).map { |n|\n" +
    "    Fiber.yield(\"map%(n)\")\n" +
    "    return n * 2\n" +
    "  }.where { |n|\n" +
    "    Fiber.yield(\"where%(n)\")\n" +
    "    return n > 4\n" +
    "  }.skip(0).take(2)\n" +
    "  var result = []\n" +
    "  for (value in values) result.add(value)\n" +
    "  return result.join(\",\")\n" +
    "}\n" +
    "while (!worker.isDone) System.print(worker.call())\n"
  expect_fiber_output(source, [
    "map1", "where2", "map2", "where4", "map3", "where6", "map3", "map4", "where8",
    "map4", "6,8",
  ])
}

///|
test "Fiber resumes user iteration, list sorting and streaming output" {
  let source =
    #|class Pair is Sequence {
    #|  construct new() {}
    #|  iterate(previous) {
    #|    if (previous == 2) return false
    #|    var next = previous ? previous + 1 : 1
    #|    Fiber.yield(next)
    #|    return next
    #|  }
    #|  iteratorValue(index) { Fiber.yield(index * 10) }
    #|}
    #|class Label {
    #|  construct new() {}
    #|  toString {
    #|    Fiber.yield("format")
    #|    return "!"
    #|  }
    #|}
    #|var work = Fiber.new {
    #|  if (Pair.new().isEmpty) Fiber.abort("unexpected empty sequence")
    #|  var items = [3]
    #|  items.addAll(Pair.new())
    #|  items.sort { |left, right|
    #|    Fiber.yield("compare %(left) %(right)")
    #|    return left < right
    #|  }
    #|  var mapped = items.map { |item| "%(item)" }
    #|  var iterator = mapped.iterate(null)
    #|  if (mapped.isEmpty) Fiber.abort("unexpected empty sequence")
    #|  var guarded = items.map { |item| Fiber.abort("unexpected transformation") }
    #|  if (guarded.skip(1).isEmpty) Fiber.abort("unexpected empty skip")
    #|  if (!guarded.skip(3).isEmpty) Fiber.abort("unexpected nonempty skip")
    #|  if (guarded.take(1).isEmpty) Fiber.abort("unexpected empty take")
    #|  if (!guarded.take(0).isEmpty) Fiber.abort("unexpected nonempty take")
    #|  if (mapped.iteratorValue(iterator) != "1") Fiber.abort("wrong value")
    #|  System.writeAll(mapped)
    #|  System.print(Label.new())
    #|  return items
    #|}
    #|System.print(work.call())
    #|System.print(work.call())
    #|System.print(work.call())
    #|System.print(work.call(1))
    #|System.print(work.call())
    #|System.print(work.call(2))
    #|System.print(work.call())
    #|System.print(work.call())
    #|System.print(work.call())
  expect_fiber_output(source, [
    "1", "1", "10", "2", "20", "compare 3 2", "compare 1 2", "123format", "!", "[1, 2, 3]",
  ])
}

///|
test "Fiber resumes nested collection formatting without replay" {
  let source =
    #|class Label {
    #|  construct new() {}
    #|  toString {
    #|    System.print("before")
    #|    var value = Fiber.yield("format")
    #|    return value
    #|  }
    #|}
    #|var worker = Fiber.new {
    #|  System.print([Label.new(), {"key": [Label.new()]}])
    #|}
    #|System.print(worker.call())
    #|System.print(worker.call("first"))
    #|worker.call("second")
  expect_fiber_output(source, [
    "before", "format", "before", "format", "[first, {key: [second]}]",
  ])
}

///|
test "fibers suspend through constructors and super constructors" {
  let source = "class Base {\n" +
    "  construct new() { _base = Fiber.yield(\"base\") }\n" +
    "  base {\n return _base \n}\n" +
    "}\n" +
    "class Child is Base {\n" +
    "  construct new() {\n super()\n _child = Fiber.yield(\"child\") \n}\n" +
    "  total {\n return this.base + _child \n}\n" +
    "}\n" +
    "var fiber = Fiber.new {\n var child = Child.new()\n return child.total\n}\n" +
    "System.print(fiber.call())\n" +
    "System.print(fiber.call(20))\n" +
    "System.print(fiber.call(22))\n"
  expect_fiber_output(source, ["base", "child", "42"])
}

///|
test "worker fibers transfer control and values directly" {
  let source = "var main = Fiber.current\n" +
    "var left = null\n" +
    "var right = null\n" +
    "left = Fiber.new {\n" +
    "  var reply = right.transfer(\"left to right\")\n" +
    "  System.print(reply)\n" +
    "  var resumed = main.transfer(\"left to main\")\n" +
    "  return resumed\n" +
    "}\n" +
    "right = Fiber.new { |message|\n" +
    "  System.print(message)\n" +
    "  return left.transfer(\"right to left\")\n" +
    "}\n" +
    "System.print(left.transfer())\n" +
    "System.print(left.transfer(\"finish left\"))\n" +
    "System.print(left.isDone)\n" +
    "System.print(right.transfer(\"finish right\"))\n" +
    "System.print(right.isDone)\n"
  expect_fiber_output(source, ["left to right", "right to left", "left to main"])
}

///|
test "a fiber can transfer directly to itself" {
  let source = "var fiber = Fiber.new { fiber.transfer() }\n" +
    "System.print(fiber.call())\n"
  expect_fiber_output(source, ["null"])
}
