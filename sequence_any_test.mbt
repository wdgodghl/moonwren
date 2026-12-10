///|
test "Sequence any preserves callback results in the expression API" {
  for
    (source, expected) in [
      ("[null].any { |x| x }", @moonwren.Value::null()),
      ("[false, null].any { |x| x }", @moonwren.Value::null()),
      ("[null, false].any { |x| x }", @moonwren.Value::bool(false)),
      ("[].any { |x| x }", @moonwren.Value::bool(false)),
      ("[].any(42)", @moonwren.Value::bool(false)),
      ("[false, 0, null].any { |x| x }", @moonwren.Value::number(0.0)),
      ("[null, \"\", false].any { |x| x }", @moonwren.Value::string("")),
      (
        "[false, \"found\", null].any { |x| x }",
        @moonwren.Value::string("found"),
      ),
    ] {
    match @moonwren.evaluate(source) {
      @moonwren.EvaluationSucceeded(value) => assert_eq(value, expected)
      @moonwren.EvaluationFailed(issue) => fail(issue.message)
    }
  }
}

///|
test "Sequence any retains the final falsey value for every short input" {
  for length = 1; length <= 5; length = length + 1 {
    for pattern = 0; pattern < 1 << length; pattern = pattern + 1 {
      let values : Array[String] = []
      for index = 0; index < length; index = index + 1 {
        values.push(
          if ((pattern >> index) & 1) == 0 {
            "false"
          } else {
            "null"
          },
        )
      }
      let source = "[" + values.join(", ") + "].any { |x| x }"
      let expected = if ((pattern >> (length - 1)) & 1) == 0 {
        @moonwren.Value::bool(false)
      } else {
        @moonwren.Value::null()
      }
      match @moonwren.evaluate(source) {
        @moonwren.EvaluationSucceeded(value) => assert_eq(value, expected)
        @moonwren.EvaluationFailed(issue) => fail(issue.message)
      }
      match @moonwren.run(source) {
        @moonwren.ProgramCompleted(value, _) => assert_eq(value, expected)
        @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
      }
    }
  }
}
