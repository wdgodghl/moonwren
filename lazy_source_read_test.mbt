///|
test "lazy map filters freshly read the source in both public execution APIs" {
  let prefix =
    #|Fn.new {
    #|  class Probe is Sequence {
    #|    construct new(changing) {
    #|      _changing = changing
    #|      _reads = 0
    #|    }
    #|    reads { _reads }
    #|    iterate(cursor) { cursor == null ? 0 : (cursor < 2 ? cursor + 1 : false) }
    #|    iteratorValue(cursor) {
    #|      _reads = _reads + 1
    #|      return _changing ? cursor + _reads : cursor + 1
    #|    }
    #|  }
  for (changing, expected) in [("false", "[2, 3]|5"), ("true", "[4, 7]|5")] {
    let source = prefix +
      "\nvar source = Probe.new(" +
      changing +
      ")\n" +
      "var values = source.map { |x| x }.where { |x| x > 1 }.toList\n" +
      "return \"%(values)|%(source.reads)\"\n}.call()"
    match @moonwren.evaluate(source) {
      @moonwren.EvaluationSucceeded(value) =>
        assert_eq(value, @moonwren.Value::string(expected))
      @moonwren.EvaluationFailed(issue) => fail(issue.message)
    }
    match @moonwren.run(source) {
      @moonwren.ProgramCompleted(value, _) =>
        assert_eq(value, @moonwren.Value::string(expected))
      @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
    }
  }
}
